import 'dart:convert';
import 'dart:math';

/// A function that the model may call, as another program describes it.
class FunctionTool {
  final String name;
  final String description;

  /// The JSON schema of its arguments.
  final Map<String, dynamic> parameters;

  const FunctionTool(
    this.name, {
    this.description = '',
    this.parameters = const {'type': 'object', 'properties': {}},
  });

  Map<String, dynamic> toJson() => {
    'type': 'function',
    'function': {
      'name': name,
      'description': description,
      'parameters': parameters,
    },
  };
}

/// A call that the model wrote.
class FunctionCall {
  final String id;
  final String name;

  /// JSON, or what the model wrote where nobody can read that as JSON.
  final String arguments;

  FunctionCall(this.name, this.arguments) : id = _newId();

  /// Nine letters and digits, since Mistral takes no other length.
  static String _newId() {
    const letters =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    return [
      for (var i = 0; i < 9; i++) letters[_random.nextInt(letters.length)],
    ].join();
  }

  static final _random = Random();
}

/// Takes the function calls out of an answer while the model writes it.
///
/// Every family of models writes them in its own way:
///
///     Qwen         <tool_call>{"name": "read", "arguments": {"path": "a"}}</tool_call>
///     Qwen3 Coder  <tool_call><function=read><parameter=path>a</parameter></function></tool_call>
///     Gemma 4      <|tool_call>call:read{path:<|"|>a<|"|>}<tool_call|>
///     Mistral      [TOOL_CALLS]read[ARGS]{"path": "a"}
///     Llama        {"name": "read", "parameters": {"path": "a"}}
///
/// Small models often forget the marks around the JSON, or put it in a code
/// block instead.
class FunctionCallReader {
  FunctionCallReader(this.tools, {this.onlyOne = false});

  final List<FunctionTool> tools;

  /// Whether the caller wants no more than one call at a time.
  final bool onlyOne;

  final calls = <FunctionCall>[];

  /// Whether the calls are complete and nothing else in the answer matters.
  /// A model that keeps writing after its calls only guesses their results.
  bool get isDone => _isDone;
  bool _isDone = false;

  /// What starts a call, and what ends it. Without an end it is the last thing
  /// in the answer.
  static const _marks = {
    '<tool_call>': '</tool_call>',
    '<|tool_call>': '<tool_call|>',
    '<function=': '</function>',
    '[TOOL_CALLS]': _untilTheEnd,
    '<|python_tag|>': _untilTheEnd,
  };
  static const _untilTheEnd = '';

  /// The start of JSON that may be a call without marks, on its own or in
  /// something like a code block. The groups are what comes before the JSON,
  /// its first name, and the text there.
  static final _json = RegExp(
    r'((?:```\w*|<\w+>)?\s*)(?:\[\s*)?\{\s*"(\w+)"\s*:\s*(?:"([^"]*)"|[^"\s])',
  );

  /// A text that is too short to tell whether it becomes [_json].
  static final _maybeJson = RegExp(
    r'(?:`{1,2}|```\w*\s*|<\w*|<\w+>\s*)?'
    r'(?:\[\s*)?(?:\{\s*(?:"\w*(?:"\s*(?::\s*(?:"[^"]*)?)?)?)?)?$',
  );

  /// Characters that calls start with.
  static final _places = RegExp(r'[<\[`{]');

  /// What can stand between two calls, and the part of it that arrived.
  static final _between = RegExp(r'(?:\s|```|</\w+>|<tool_call\|>|[,;\]])*');
  static final _maybeBetween = RegExp(r'(?:`{1,2}|</?\w*|<tool_call\|?)$');

  /// The part of the answer that was not given out yet.
  String _buffer = '';

  /// Whether the answer has words outside of calls.
  bool _hasText = false;

  /// What ends the call that is being written, or null while there is none.
  String? _end;

  /// Where its JSON starts in the buffer, when it has no marks.
  int? _jsonAt;
  _Brackets _brackets = _Brackets();

  /// How much of the buffer was searched for the end of the call.
  int _searched = 0;

  bool get _isInCall => _end != null || _jsonAt != null;

  /// Adds the next [piece] of the answer. Returns the text that is certainly
  /// not part of a call.
  String add(String piece) {
    if (_isDone) return '';
    _buffer += piece;
    final text = StringBuffer();
    while (!_isDone && (_isInCall ? _finishCall(text) : _findCall(text))) {}
    return '$text';
  }

  /// Ends the answer, and returns the rest of its text.
  ///
  /// [wasCut] tells that there was no more room for the answer. A call that
  /// isn't complete is left out then, because half a file must not be saved.
  String close({bool wasCut = false}) {
    if (_isDone) return '';
    var rest = '';
    if (_isInCall) {
      final body = _buffer.substring(_jsonAt ?? 0);
      final found = _callsIn(body, isLast: !wasCut) ?? const [];
      final broken = found.isEmpty ? _brokenCall(body) : null;
      _keep([...found, if (!wasCut) ?broken]);
      final wasCall = broken != null || wasCut && _jsonAt == null;
      if (found.isEmpty && !wasCall) rest = _buffer;
    } else if (calls.isEmpty) {
      rest = _buffer;
    }
    _isDone = true;
    return _trimmed(rest.trimRight());
  }

  /// Looks for the start of a call, and gives out the [text] before it.
  /// Returns whether there is one.
  bool _findCall(StringBuffer text) {
    if (calls.isNotEmpty) {
      _buffer = _buffer.substring(_between.matchAsPrefix(_buffer)!.end);
      if (_buffer.isEmpty || _maybeBetween.matchAsPrefix(_buffer) != null) {
        return false;
      }
    }
    for (final place in _places.allMatches(_buffer)) {
      if (calls.isNotEmpty && place.start > 0) break;
      final rest = _buffer.substring(place.start);
      final mark = _marks.keys.where(rest.startsWith).firstOrNull;
      if (mark != null) {
        _give(place.start, text);
        // The name of the function belongs to this mark.
        _buffer = mark == '<function=' ? rest : rest.substring(mark.length);
        _end = _marks[mark];
        _searched = 0;
        return true;
      }
      final json = _startsLine(place.start) ? _json.matchAsPrefix(rest) : null;
      if (json != null && _mayBeCall(json[2]!, json[3])) {
        _give(place.start, text);
        _jsonAt = _searched = _buffer.length - rest.length + json[1]!.length;
        _brackets = _Brackets();
        return true;
      }
      if (_marks.keys.any((mark) => mark.startsWith(rest)) ||
          _startsLine(place.start) && _maybeJson.matchAsPrefix(rest) != null) {
        _give(place.start, text);
        return false;
      }
    }
    if (calls.isEmpty) {
      _give(_buffer.length, text);
    } else {
      _isDone = true;
    }
    return false;
  }

  bool _startsLine(int index) {
    final lineBreak = _buffer.substring(0, index).lastIndexOf('\n');
    return (lineBreak >= 0 || !_hasText) &&
        _buffer.substring(lineBreak + 1, index).trim().isEmpty;
  }

  bool _mayBeCall(String key, String? value) => switch (key) {
    'name' => value != null && _known(value) != null,
    'function' => value == null || _known(value) != null,
    'type' || 'id' || 'tool_call' || 'tool_calls' => true,
    'arguments' || 'parameters' => true,
    _ => false,
  };

  /// The function that the model means with [name], such as `functions.read`.
  String? _known(String name) {
    final names = tools.map((tool) => tool.name);
    return [
      name.trim(),
      name.trim().split('.').last,
    ].where(names.contains).firstOrNull;
  }

  /// Gives out the buffer up to [end]. Spaces there stay, since they are left
  /// out when a call follows.
  void _give(int end, StringBuffer text) {
    final ready = _buffer.substring(0, end).trimRight();
    _buffer = _buffer.substring(ready.length);
    text.write(_trimmed(ready));
  }

  /// Leaves out the spaces before the first word of the answer.
  String _trimmed(String text) {
    if (!_hasText) text = text.trimLeft();
    _hasText |= text.isNotEmpty;
    return text;
  }

  /// Reads the call that is being written, once its end is there. Returns
  /// whether to go on with the rest of the buffer.
  bool _finishCall(StringBuffer text) {
    final end = _end;
    if (end == null) return _finishJson(text);
    if (end == _untilTheEnd) return false;

    final at = _buffer.indexOf(end, _searched);
    if (at < 0) {
      _searched = max(0, _buffer.length - end.length);
      return false;
    }
    final body = _buffer.substring(0, at);
    final found = _callsIn(body);
    final broken = found != null && found.isEmpty ? _brokenCall(body) : null;
    if (found == null || found.isEmpty && broken == null) {
      // This end belongs to a text in the call.
      _searched = at + end.length;
      return true;
    }
    _end = null;
    _buffer = _buffer.substring(at + end.length);
    _keep([...found, ?broken]);
    return true;
  }

  bool _finishJson(StringBuffer text) {
    final start = _jsonAt!;
    while (_searched < _buffer.length && !_brackets.close(_buffer[_searched])) {
      _searched++;
    }
    if (_searched == _buffer.length) return false;

    final end = ++_searched;
    final json = _buffer.substring(start, end);
    try {
      final found = _fromJson(_ValueReader(json, 0).read());
      if (found.isEmpty) text.write(_trimmed(_buffer.substring(0, end)));
      _jsonAt = null;
      _buffer = _buffer.substring(end);
      _keep(found);
    } catch (_) {
      // It is only readable, if at all, when the answer is complete.
      if (_brokenCall(json) == null) {
        text.write(_trimmed(_buffer.substring(0, end)));
        _buffer = _buffer.substring(end);
      } else {
        _buffer = _buffer.substring(start);
        _end = _untilTheEnd;
      }
      _jsonAt = null;
    }
    return true;
  }

  /// Adds the calls that were [found]. A small model can write the same one
  /// again and again.
  void _keep(List<FunctionCall> found) {
    for (final call in found) {
      _isDone |= calls.any(
        (other) => other.name == call.name && other.arguments == call.arguments,
      );
      if (_isDone) return;
      calls.add(call);
      _isDone |= onlyOne;
    }
  }

  /// A name in front of its arguments: `call:read{` or `read[ARGS]{`.
  static final _named = RegExp(
    r'\s*(?:call:)?([^\s{}\[\]<>":,]+)\s*'
    r'(?:\[CALL_ID\]\w+\s*)?(?:\[ARGS\]\s*)?(?=\{)',
  );

  static final _betweenValues = RegExp(r'(?:\s|[,;]|\[TOOL_CALLS\])*');

  /// The calls in the [body] of a call, or null when that is not complete.
  ///
  /// [isLast] tells that nothing follows, so that brackets may be missing.
  List<FunctionCall>? _callsIn(String body, {bool isLast = false}) {
    if (body.contains('<function=')) {
      final isComplete = isLast || _end == '</function>';
      if (!isComplete && !body.contains('</function>')) return null;
      return [
        for (final part in body.split('<function=').skip(1)) _fromTags(part),
      ];
    }
    final found = <FunctionCall>[];
    try {
      final reader = _ValueReader(body, 0, isLast: isLast);
      while (reader.skip(_betweenValues)) {
        final name = _named.matchAsPrefix(body, reader.at);
        if (name != null) reader.at = name.end;
        final value = reader.read();
        found.addAll(
          name == null ? _fromJson(value) : [_call(name[1]!, value)],
        );
      }
    } on _Incomplete {
      if (!isLast && _end != _untilTheEnd) return null;
    } on FormatException {
      // What was readable counts.
    }
    return found;
  }

  List<FunctionCall> _fromJson(Object? value) {
    if (value is List) return [for (final item in value) ..._fromJson(item)];
    if (value is! Map) return const [];
    final inner = value['tool_calls'] ?? value['tool_call'];
    if (inner != null) return _fromJson(inner);
    if (value['function'] is Map) return _fromJson(value['function']);

    final name = value['name'] ?? value['function'];
    // Without marks, other JSON can have a name too.
    if (name is! String || _jsonAt != null && _known(name) == null) {
      return const [];
    }
    return [_call(name, value['arguments'] ?? value['parameters'])];
  }

  /// A call as Qwen3 Coder writes it, from the name on.
  FunctionCall _fromTags(String body) {
    final values = RegExp(
      r'<parameter=([^>\n]+)>\n?(.*?)\n?'
      r'(?:</parameter>|(?=<parameter=)|(?=</function>)|$)',
      dotAll: true,
    ).allMatches(body);
    return _call(RegExp(r'[^>\n]*').stringMatch(body)!, {
      for (final value in values) value[1]!.trim(): value[2]!,
    });
  }

  /// A call with arguments that nobody can read. The program that gets it can
  /// tell the model what is wrong. Returns null when [body] names no function.
  FunctionCall? _brokenCall(String body) {
    final name = RegExp(r'"name"\s*:\s*"([^"]+)"').firstMatch(body);
    if (name == null) {
      final other = _named.matchAsPrefix(body);
      if (other == null || _jsonAt != null) return null;
      return FunctionCall(other[1]!, body.substring(other.end).trim());
    }
    if (_jsonAt != null && _known(name[1]!) == null) return null;
    final arguments = RegExp(
      r'"(?:arguments|parameters)"\s*:\s*',
    ).firstMatch(body);
    return FunctionCall(
      name[1]!,
      arguments == null ? '{}' : body.substring(arguments.end).trim(),
    );
  }

  FunctionCall _call(String name, Object? arguments) {
    name = _known(name) ?? name.trim();
    if (arguments is String) {
      try {
        arguments = _ValueReader(arguments, 0, isLast: true).read();
      } catch (_) {
        // The program that gets the call can explain what is wrong.
      }
    }
    arguments ??= const <String, dynamic>{};
    if (arguments is! Map) return FunctionCall(name, jsonEncode(arguments));

    final schemas = tools
        .where((tool) => tool.name == name)
        .firstOrNull
        ?.parameters['properties'];
    return FunctionCall(
      name,
      jsonEncode({
        for (final MapEntry(:key, :value) in arguments.entries)
          '$key': _fitted(value, schemas is Map ? schemas[key] : null),
      }),
    );
  }

  /// Gives [value] the type in the [schema]. Models write `"5"` for 5, or the
  /// content of a JSON file as JSON where it has to be a text.
  static Object? _fitted(Object? value, Object? schema) {
    final types = _types(schema);
    if (types.isEmpty) return value;
    if (types.contains('string')) {
      if (types.length > 1 || value is String || value == null) return value;
      return value is num || value is bool
          ? '$value'
          : const JsonEncoder.withIndent('  ').convert(value);
    }
    if (value is! String) return value;
    try {
      final read = _ValueReader(value, 0, isLast: true).read();
      final fits = switch (read) {
        num() => types.contains('number') || types.contains('integer'),
        bool() => types.contains('boolean'),
        List() => types.contains('array'),
        Map() => types.contains('object'),
        null => types.contains('null'),
        _ => false,
      };
      return fits ? read : value;
    } catch (_) {
      return value;
    }
  }

  static Set<Object?> _types(Object? schema) {
    if (schema is! Map) return const {};
    return {
      if (schema['type'] case final List types) ...types else ?schema['type'],
      for (final key in const ['anyOf', 'oneOf'])
        if (schema[key] case final List options)
          for (final option in options) ..._types(option),
    };
  }
}

/// Follows the brackets of JSON to find its end.
class _Brackets {
  int _open = 0;
  bool _isText = false;
  bool _isEscaped = false;

  /// Takes the next [char]. Returns whether it closes the last bracket.
  bool close(String char) {
    if (_isEscaped) {
      _isEscaped = false;
    } else if (char == r'\') {
      _isEscaped = _isText;
    } else if (char == '"') {
      _isText = !_isText;
    } else if (!_isText && '{['.contains(char)) {
      _open++;
    } else if (!_isText && '}]'.contains(char)) {
      return --_open == 0;
    }
    return false;
  }
}

/// The text ends in the middle of a value.
class _Incomplete implements Exception {
  const _Incomplete();
}

/// Reads JSON the way models write it: also with line breaks and quotes in a
/// text that should be escaped, with a comma too many, or with names and texts
/// in the style of Gemma, such as `{path:<|"|>a.txt<|"|>}`.
///
/// Valid JSON always means the same here as anywhere else.
class _ValueReader {
  _ValueReader(this.text, this.at, {this.isLast = false});

  final String text;

  /// Where the next value starts.
  int at;

  /// Whether nothing follows, so that brackets may be missing at the end.
  final bool isLast;

  static const _gemmaQuote = '<|"|>';

  /// Skips what fits the [pattern]. Returns whether something follows.
  bool skip(RegExp pattern) {
    at = pattern.matchAsPrefix(text, at)?.end ?? at;
    return at < text.length;
  }

  static final _spaces = RegExp(r'\s*');
  static final _separators = RegExp(r'[\s,]*');

  Object? read() {
    if (!skip(_spaces)) throw const _Incomplete();
    if (text.startsWith(_gemmaQuote, at)) return _gemmaText();
    return switch (text[at]) {
      '{' => _object(),
      '[' => _list(),
      '"' || "'" => _text(text[at]),
      _ => _word(),
    };
  }

  Map<String, dynamic> _object() {
    final object = <String, dynamic>{};
    at++;
    while (_hasMore('}')) {
      final String name;
      if (text.startsWith(_gemmaQuote, at)) {
        name = _gemmaText();
      } else if (text[at] == '"' || text[at] == "'") {
        name = _text(text[at]);
      } else {
        final end = text.indexOf(RegExp(r'[:{}\[\]"\n]'), at);
        if (end < 0) throw const _Incomplete();
        name = text.substring(at, end).trim();
        at = end;
      }
      if (!skip(_spaces)) throw const _Incomplete();
      if (text[at] != ':') throw FormatException('No value', text, at);
      at++;
      object[name] = read();
    }
    return object;
  }

  List<Object?> _list() {
    final list = <Object?>[];
    at++;
    while (_hasMore(']')) {
      list.add(read());
    }
    return list;
  }

  bool _hasMore(String end) {
    if (!skip(_separators)) {
      if (isLast) return false;
      throw const _Incomplete();
    }
    if (text[at] != end) return true;
    at++;
    return false;
  }

  String _gemmaText() {
    final start = at + _gemmaQuote.length;
    final end = text.indexOf(_gemmaQuote, start);
    if (end < 0) throw const _Incomplete();
    at = end + _gemmaQuote.length;
    return text.substring(start, end);
  }

  static final _afterText = RegExp(r'\s*(?:[,:}\]]|$)');

  String _text(String quote) {
    final value = StringBuffer();
    for (at++; at < text.length; at++) {
      final char = text[at];
      if (char == quote && _afterText.matchAsPrefix(text, at + 1) != null) {
        at++;
        return '$value';
      }
      if (char != r'\' || at + 1 == text.length) {
        value.write(char);
        continue;
      }
      at++;
      switch (text[at]) {
        case 'n':
          value.write('\n');
        case 't':
          value.write('\t');
        case 'r':
          value.write('\r');
        case 'b':
          value.write('\b');
        case 'f':
          value.write('\f');
        case '"' || "'" || r'\' || '/':
          value.write(text[at]);
        case 'u' when _hexAt(at + 1) != null:
          value.writeCharCode(_hexAt(at + 1)!);
          at += 4;
        default:
          // Such as \d in a search pattern
          value.write('\\${text[at]}');
      }
    }
    throw const _Incomplete();
  }

  int? _hexAt(int start) => start + 4 > text.length
      ? null
      : int.tryParse(text.substring(start, start + 4), radix: 16);

  Object? _word() {
    final end = text.indexOf(RegExp(r'[,\]}\n]'), at);
    if (end < 0 && !isLast) throw const _Incomplete();
    final word = text.substring(at, end < 0 ? null : end).trim();
    if (word.isEmpty) throw FormatException('No value', text, at);
    at = end < 0 ? text.length : end;
    return switch (word) {
      'true' || 'True' => true,
      'false' || 'False' => false,
      'null' || 'None' => null,
      _ => num.tryParse(word) ?? word,
    };
  }
}
