import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:project_vortexq8/services/function_calls.dart';

const _write = FunctionTool(
  'write_file',
  description: 'Writes a text file',
  parameters: {
    'type': 'object',
    'properties': {
      'path': {'type': 'string'},
      'content': {'type': 'string'},
      'mode': {'type': 'integer'},
      'backup': {'type': 'boolean'},
      'tags': {
        'type': ['array', 'null'],
      },
    },
    'required': ['path', 'content'],
  },
);
const _read = FunctionTool('read');

/// What the reader makes of [answer] when it comes in pieces of [size].
({String text, List<(String, Object?)> calls}) _split(
  String answer, {
  int? size,
  bool wasCut = false,
  bool onlyOne = false,
}) {
  final reader = FunctionCallReader(const [_write, _read], onlyOne: onlyOne);
  final text = StringBuffer();
  final length = size ?? answer.length;
  for (var i = 0; i < answer.length; i += length) {
    final end = i + length > answer.length ? answer.length : i + length;
    text.write(reader.add(answer.substring(i, end)));
  }
  text.write(reader.close(wasCut: wasCut));
  return (
    text: '$text',
    calls: [
      for (final call in reader.calls) (call.name, _decoded(call.arguments)),
    ],
  );
}

Object? _decoded(String arguments) {
  try {
    return jsonDecode(arguments);
  } catch (_) {
    return arguments;
  }
}

/// Checks [answer] in one piece and in small ones.
void _expect(
  String answer, {
  String text = '',
  List<(String, Object?)> calls = const [],
  bool wasCut = false,
}) {
  for (final size in [null, 1, 2, 3, 7, 20]) {
    final split = _split(answer, size: size, wasCut: wasCut);
    expect(split.text, text, reason: 'text in pieces of $size');
    expect(
      [for (final (name, _) in split.calls) name],
      [for (final (name, _) in calls) name],
      reason: 'calls in pieces of $size: ${split.calls}',
    );
    for (final (i, (_, arguments)) in calls.indexed) {
      expect(split.calls[i].$2, arguments, reason: 'pieces of $size');
    }
  }
}

void main() {
  const code = 'name = input("Name? ")\nprint(f\'Hi "{name}"\\n\')\n';
  const hello = ('write_file', {'path': 'hello.py', 'content': code});
  final json = jsonEncode({'path': 'hello.py', 'content': code});
  const readA = ('read', {'path': 'a.txt'});
  const readB = ('read', {'path': 'b.txt'});

  group('finds the calls of', () {
    test('Qwen', () {
      _expect(
        '<tool_call>\n{"name": "write_file", "arguments": $json}\n</tool_call>',
        calls: [hello],
      );
      _expect(
        'I will read both.\n\n'
        '<tool_call>\n{"name": "read", "arguments": {"path": "a.txt"}}\n'
        '</tool_call>\n<tool_call>\n'
        '{"name": "read", "arguments": {"path": "b.txt"}}\n</tool_call>',
        text: 'I will read both.',
        calls: [readA, readB],
      );
    });

    test('Qwen3 Coder, which writes values as they are', () {
      const call =
          '<function=write_file>\n<parameter=path>\nhello.py\n</parameter>\n'
          '<parameter=content>\n$code\n</parameter>\n<parameter=mode>\n420\n'
          '</parameter>\n<parameter=backup>\nTrue\n</parameter>\n</function>';
      const all = (
        'write_file',
        {'path': 'hello.py', 'content': code, 'mode': 420, 'backup': true},
      );
      _expect('<tool_call>\n$call\n</tool_call>', calls: [all]);
      // It sometimes forgets the first mark.
      _expect('Sure.\n$call\n</tool_call>', text: 'Sure.', calls: [all]);
    });

    test('Gemma 4', () {
      _expect(
        '<|tool_call>call:write_file{backup:false,content:<|"|>$code<|"|>,'
        'mode:420,path:<|"|>hello.py<|"|>,tags:[<|"|>a<|"|>,<|"|>b<|"|>]}'
        '<tool_call|>',
        calls: [
          (
            'write_file',
            {
              'backup': false,
              'content': code,
              'mode': 420,
              'path': 'hello.py',
              'tags': ['a', 'b'],
            },
          ),
        ],
      );
      _expect(
        '<|tool_call>call:read{path:<|"|>a.txt<|"|>}<tool_call|>'
        '<|tool_call>call:read{path:<|"|>b.txt<|"|>}<tool_call|>',
        calls: [readA, readB],
      );
    });

    test('Mistral', () {
      _expect(
        '[TOOL_CALLS][{"name": "read", "arguments": {"path": "a.txt"}}, '
        '{"name": "read", "arguments": {"path": "b.txt"}}]',
        calls: [readA, readB],
      );
      _expect(
        '[TOOL_CALLS]read[ARGS]{"path": "a.txt"}'
        '[TOOL_CALLS]read[CALL_ID]x1[ARGS]{"path": "b.txt"}',
        calls: [readA, readB],
      );
    });

    test('Llama', () {
      _expect(
        '{"name": "read", "parameters": {"path": "a.txt"}}',
        calls: [readA],
      );
      _expect(
        '<|python_tag|>{"name": "read", "parameters": {"path": "a.txt"}}',
        calls: [readA],
      );
    });

    test('small models that forget the marks', () {
      _expect(
        '```json\n{\n  "name": "write_file",\n  "arguments": $json\n}\n```',
        calls: [hello],
      );
      _expect(
        'Here you go:\n\n```\n[{"name": "read", "arguments": '
        '{"path": "a.txt"}}]\n```\nThis reads the file.',
        text: 'Here you go:',
        calls: [readA],
      );
      _expect(
        '<tools>\n{"name": "read", "arguments": {"path": "a.txt"}}\n</tools>',
        calls: [readA],
      );
      _expect(
        '{"type": "function", "function": {"name": "read", '
        '"arguments": "{\\"path\\": \\"a.txt\\"}"}}',
        calls: [readA],
      );
      _expect(
        '{"tool_call": {"name": "functions.read", '
        '"arguments": {"path": "a.txt"}}}',
        calls: [readA],
      );
    });
  });

  test('leaves answers without calls as they are', () {
    for (final answer in [
      'Hello!',
      'Use a < b, `code`, [a link](https://example.com) and {braces}.',
      '# Title\n\n- one\n- two\n\n```python\nprint({"name": "read"})\n```\nEnd',
      '```json\n{"name": "Alice", "age": 3}\n```\n\nThat is a person.',
      '```json\n[{"id": 1, "tags": ["a"]}, {"id": 2}]\n```\nTwo items.',
      '{"type": "object", "properties": {}}',
      'It ends with an open [',
      'It ends with <tool',
      '`',
    ]) {
      _expect(answer, text: answer);
    }
    _expect('\n\n  Hello  \n', text: 'Hello');
  });

  test('gives out text at once', () {
    final reader = FunctionCallReader(const [_read]);
    expect(reader.add('I will'), 'I will');
    expect(reader.add(' look <'), ' look');
    expect(reader.add('b>here</b> '), ' <b>here</b>');
    expect(reader.add('\n\n<tool'), '');
    expect(reader.add('_call>{"name": "read", "arguments": {}}</tool'), '');
    expect(reader.calls, isEmpty);
    expect(reader.add('_call>'), '');
    expect(reader.calls.single.arguments, '{}');
    expect(reader.isDone, isFalse);
  });

  group('reads what is almost JSON', () {
    void expectArguments(String written, Map<String, Object?> arguments) =>
        _expect(
          '<tool_call>{"name": "write_file", "arguments": $written}'
          '</tool_call>',
          calls: [('write_file', arguments)],
        );

    test('with line breaks, quotes and signs that should be escaped', () {
      expectArguments('{"content": "one\n\ttwo"}', {'content': 'one\n\ttwo'});
      expectArguments(
        r'''{"content": "\d+ it\'s \u00e9"}''',
        {'content': r"\d+ it's é"},
      );
      expectArguments('{"content": "print("hi")", "path": "a.py",}', {
        'content': 'print("hi")',
        'path': 'a.py',
      });
    });

    test('with names and words of Python', () {
      expectArguments("{'path': 'a.py', 'backup': True, 'tags': None}", {
        'path': 'a.py',
        'backup': true,
        'tags': null,
      });
    });

    test('with values of another type than the function takes', () {
      expectArguments(
        '{"mode": "420", "backup": "false", "path": 5, '
        '"tags": "[\\"a\\", 1]", "other": "7"}',
        {
          'mode': 420,
          'backup': false,
          'path': '5',
          'tags': ['a', 1],
          'other': '7',
        },
      );
      expectArguments('{"content": {"a": [1]}, "mode": "many"}', {
        'content': '{\n  "a": [\n    1\n  ]\n}',
        'mode': 'many',
      });
    });
  });

  test('is not confused by marks inside of a text', () {
    for (final content in [
      'Write <tool_call>{}</tool_call> to call.',
      'It says "</tool_call>" and more',
    ]) {
      _expect(
        '<tool_call>${jsonEncode({
          'name': 'write_file',
          'arguments': {'content': content},
        })}</tool_call>',
        calls: [
          ('write_file', {'content': content}),
        ],
      );
    }
  });

  group('at the end of an answer', () {
    test('finishes a call that only misses its marks and brackets', () {
      _expect(
        '<tool_call>\n{"name": "read", "arguments": {"path": "a.txt"}',
        calls: [readA],
      );
      _expect(
        '<tool_call>\n<function=read>\n<parameter=path>\na.txt',
        calls: [readA],
      );
      _expect('<|tool_call>call:read{path:<|"|>a.txt<|"|>', calls: [readA]);
    });

    test('leaves out a call that was cut', () {
      for (final start in [
        '<tool_call>\n{"name": "write_file", "arguments": {"content": "on',
        '<tool_call>\n<function=write_file>\n<parameter=content>\nif x:\n  on',
        '<|tool_call>call:write_file{content:<|"|>on',
        '{"name": "write_file", "arguments": {"content": "on',
      ]) {
        _expect('Wait.\n$start', text: 'Wait.', wasCut: true);
      }
      _expect(
        '```json\n{"id": 1, "a',
        text: '```json\n{"id": 1, "a',
        wasCut: true,
      );
    });

    test('passes on a call that nobody can read', () {
      _expect(
        '<tool_call>{"name": "read", "arguments": {"path" "a.txt"}}'
        '</tool_call>',
        calls: [('read', '{"path" "a.txt"}}')],
      );
      _expect(
        '```json\n{"name": "read", "arguments": {"path" "a.txt"}}\n```',
        calls: [('read', '{"path" "a.txt"}}\n```')],
      );
    });

    test('shows marks that have no call in them', () {
      _expect('<tool_call>Nothing here', text: 'Nothing here');
    });
  });

  test('stops when the model goes on after its calls', () {
    final reader = FunctionCallReader(const [_read]);
    const call =
        '<tool_call>{"name": "read", "arguments": {"path": "a"}}</tool_call>';
    reader.add('$call\n');
    expect(reader.isDone, isFalse);
    expect(reader.add('<tool_response>\nmade up'), '');
    expect(reader.isDone, isTrue);

    final repeated = FunctionCallReader(const [_read])..add('$call\n$call');
    expect(repeated.isDone, isTrue);
    expect(repeated.calls, hasLength(1));

    final one = FunctionCallReader(const [_read], onlyOne: true)..add(call);
    expect(one.isDone, isTrue);
  });

  test('gives every call its own id', () {
    final ids = {for (var i = 0; i < 50; i++) FunctionCall('read', '{}').id};
    expect(ids, hasLength(50));
    expect(ids, everyElement(matches(r'^[A-Za-z0-9]{9}$')));
  });

  test('reads a long call quickly', () {
    final content = [
      for (var i = 0; i < 4000; i++) 'void f$i() { print("{$i}"); }',
    ].join('\n');
    final watch = Stopwatch()..start();
    final split = _split(
      jsonEncode({
        'name': 'write_file',
        'arguments': {'content': content},
      }),
      size: 4,
    );
    expect((split.calls.single.$2 as Map)['content'], content);
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });
}
