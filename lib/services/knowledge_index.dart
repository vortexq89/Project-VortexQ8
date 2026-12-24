import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'knowledge_words.dart';

/// The words of a document, stored so that a search does not have to read the
/// document itself.
///
/// The file has these parts, one after the other. All numbers have their
/// lowest byte first.
///
/// * The text in compressed blocks of [_blockBytes] each
/// * Where each block starts, with 4 bytes each
/// * Where each passage starts in the text, with 4 bytes each
/// * One byte for each passage: how many words it has, and whether a page
///   starts with it
/// * For each group of words, where its words and their places start, with
///   4 bytes each
/// * The words: the last part of the hash, in how many passages it is, and how
///   many bytes its places take
/// * The names of the pages: the number from [titleSums] and the first passage
///   of the page, with 4 bytes each
/// * The places: the distance to the passage before, and how the word is used
/// * A description in JSON, its length and [_mark]
const _mark = 0x31515856; // VXQ1
const _blockBytes = 256 * 1024;

/// Passages end at the first empty line after this many bytes.
const passageBytes = 1000;
const _longestPassage = 1800;

/// A heading starts a new passage when the one before has this many bytes.
/// Shorter sections stay together.
const _shortestPassage = 500;

/// How a word is used in a passage, in the lowest bits of its place.
const inTitle = 1;
const inHeading = 2;
const _useBits = 4;

/// How often a word is in a passage, for the upper two of those bits.
int timesUsed(int use) => const [0, 1, 2, 5][use >> 2];
int _use(int times) =>
    (times == 0
        ? 0
        : times == 1
        ? 1
        : times < 4
        ? 2
        : 3) <<
    2;

/// A document or a group of pages in an index.
class IndexedDocument {
  /// What the document is, such as its name, for the app.
  final Map<String, dynamic> about;
  final int firstPassage;
  final int endPassage;
  final int pages;

  IndexedDocument({
    required this.about,
    required this.firstPassage,
    required this.endPassage,
    required this.pages,
  });

  String get name => about['name'] as String;

  /// Who wrote its pages, which start with `# Source: Title`.
  List<Map<String, dynamic>> get sources =>
      (about['sources'] as List? ?? const []).cast<Map<String, dynamic>>();

  /// Sources that see general words from one side only, such as a list of what
  /// malware does with a mutex.
  late final narrowSources = {
    for (final source in sources)
      if (source['isNarrow'] == true) source['name'] as String,
  };

  IndexedDocument._fromJson(Map<String, dynamic> json)
    : about = json['about'] as Map<String, dynamic>,
      firstPassage = json['first'] as int,
      endPassage = json['end'] as int,
      pages = json['pages'] as int;

  Map<String, dynamic> _toJson() => {
    'about': about,
    'first': firstPassage,
    'end': endPassage,
    'pages': pages,
  };
}

/// Writes documents into an index.
class KnowledgeIndexWriter {
  final RandomAccessFile _file;
  final documents = <IndexedDocument>[];

  final _block = BytesBuilder();
  final _blockStarts = <int>[0];
  final _passageStarts = <int>[];
  final _passageWords = BytesBuilder();
  final _titles = <int>[];
  var _textBytes = 0;
  var _words = 0;

  /// The places of the words, in groups by the start of their hash.
  static const _groups = 64;
  final _places = [for (var i = 0; i < _groups; i++) _Numbers()];

  KnowledgeIndexWriter(String path)
    : _file = File(path).openSync(mode: FileMode.write);

  /// Adds a text or a Markdown document.
  ///
  /// Pages start with a heading of the first level. When [about] names the
  /// `sources` of the text, only titles such as `# Source: Title` start a page,
  /// and text before the first of them is left out.
  void add(Uint8List text, Map<String, dynamic> about) {
    final first = _passageStarts.length;
    final prefixes = [
      for (final source in about['sources'] as List? ?? const [])
        utf8.encode('${(source as Map)['name']}: '),
    ];
    var pages = 0;
    for (final (start, end, prefix) in _pages(text, prefixes)) {
      final page = Uint8List.sublistView(text, start, end);
      final before = _passageStarts.length;
      _addPage(page, prefix);
      if (_passageStarts.length == before) continue;
      _addText(page);
      pages++;
      final line = page.indexOf(0x0A);
      final title = headingLevel(page, 0, page.length) == 0
          ? ''
          : utf8.decode(
              Uint8List.sublistView(page, prefix, line < 0 ? null : line),
              allowMalformed: true,
            );
      for (final sum in titleSums(title)) {
        _titles
          ..add(sum)
          ..add(before);
      }
    }
    documents.add(
      IndexedDocument(
        about: about,
        firstPassage: first,
        endPassage: _passageStarts.length,
        pages: pages,
      ),
    );
  }

  /// Cuts [page] into passages and notes their words. The first [prefix] bytes
  /// name its source.
  void _addPage(Uint8List page, int prefix) {
    final source = <int>{};
    forEachWord(page, (hash, _, _) => source.add(hash), 0, prefix);
    source.removeAll(commonWords);

    // The words in the heading of each level
    final headings = List<Set<int>>.filled(6, const {});
    var uses = <int, int>{}; // Times and marks of each word in the passage
    var words = 0;
    var start = 0;
    var isFirst = true;
    var inCode = false;

    void close(int end) {
      if (words == 0) return;
      final passage = _passageStarts.length;
      _passageStarts.add(_textBytes + start);
      _passageWords.addByte(min(words >> 2, 0x7F) | (isFirst ? 0x80 : 0));
      for (final hash in source) {
        uses[hash] = (uses[hash] ?? 0) | inHeading;
      }
      for (var level = 0; level < 6; level++) {
        for (final hash in headings[level]) {
          uses[hash] = (uses[hash] ?? 0) | (level == 0 ? inTitle : inHeading);
        }
      }
      uses.forEach((hash, use) {
        _places[hash >> 26].add(hash, passage, use & 3 | _use(use >> 2));
      });
      _words += words;
      isFirst = false;
      uses = {};
      words = 0;
      start = end;
    }

    var line = 0;
    while (line < page.length) {
      var end = page.indexOf(0x0A, line);
      if (end < 0) end = page.length;

      final fence = _fenceEnd(page, line, end);
      if (fence > 0) {
        // A fence that names a language always starts code, even when the
        // fence before it was never closed.
        inCode = !_isBlank(page, fence, end) || !inCode;
      }
      final level = inCode ? 0 : headingLevel(page, line, end);
      if (level > 0) {
        if (line - start >= _shortestPassage) close(line);
        final found = <int>{};
        final from = max(line, line == 0 ? prefix : 0);
        forEachWord(page, (hash, _, _) => found.add(hash), from, end);
        forEachPartOfNames(page, found.add, from, end);
        found.removeAll(commonWords);
        if (words > 0) {
          // The passage keeps the marks of the section that ends here.
          for (var i = 1; i < 6; i++) {
            for (final hash in headings[i]) {
              uses[hash] = (uses[hash] ?? 0) | inHeading;
            }
          }
        }
        headings[level - 1] = found;
        headings.fillRange(level, 6, const {});
      } else {
        final isBlank = _isBlank(page, line, end);
        if (isBlank && !inCode && line - start >= passageBytes ||
            words > 0 && end - start > _longestPassage) {
          close(line);
        }
        if (!isBlank) {
          forEachWord(
            page,
            (hash, _, wordEnd) {
              words++;
              if (!commonWords.contains(hash)) {
                uses[hash] = (uses[hash] ?? 0) + 4;
              }
              // Some files have a whole chapter in one line.
              if (wordEnd - start > _longestPassage) close(wordEnd);
            },
            line,
            end,
          );
        }
      }
      line = end + 1;
    }
    close(page.length);
  }

  void _addText(Uint8List text) {
    _textBytes += text.length;
    var start = 0;
    while (start < text.length) {
      final end = min(text.length, start + _blockBytes - _block.length);
      _block.add(Uint8List.sublistView(text, start, end));
      if (_block.length == _blockBytes) _closeBlock();
      start = end;
    }
  }

  void _closeBlock() {
    final bytes = _compression.encode(_block.takeBytes());
    _file.writeFromSync(bytes);
    _blockStarts.add(_blockStarts.last + bytes.length);
  }

  static final _compression = ZLibCodec(level: 9, memLevel: 9);

  /// Writes the words and closes the file. [about] describes the index.
  void close([Map<String, dynamic> about = const {}]) {
    if (_block.isNotEmpty) _closeBlock();
    final parts = <String, List<int>>{};
    void part(String name, Uint8List bytes) {
      parts[name] = [_file.positionSync(), bytes.length];
      _file.writeFromSync(bytes);
    }

    part('blocks', _uint32(_blockStarts));
    part('passages', _uint32([..._passageStarts, _textBytes]));
    part('lengths', _passageWords.takeBytes());
    part('titles', _uint32(_titles));

    // About 32 words in each group, so that a search reads little.
    final distinct = _places.fold(0, (sum, places) => sum + places.sort());
    final bits = (max(distinct, 1).bitLength - 5).clamp(0, 20);
    final groups = Uint32List(((1 << bits) + 1) * 2);
    final words = BytesBuilder(copy: false);
    final placesFile = _file.positionSync();
    var placesBytes = 0;
    var group = -1;
    var lastWord = 0;
    for (final places in _places) {
      final out = BytesBuilder();
      places.forEachWord((hash, passages, uses) {
        final own = bits == 0 ? 0 : hash >> (32 - bits);
        while (group < own) {
          group++;
          groups[group * 2] = words.length;
          groups[group * 2 + 1] = placesBytes + out.length;
          lastWord = 0;
        }
        final start = out.length;
        var last = -1;
        for (var i = 0; i < passages.length; i++) {
          _addNumber(out, (passages[i] - last - 1) << _useBits | uses[i]);
          last = passages[i];
        }
        final rest = hash & (0xFFFFFFFF >> bits);
        _addNumber(words, rest - lastWord);
        _addNumber(words, passages.length);
        _addNumber(words, out.length - start);
        lastWord = rest;
      });
      final bytes = out.takeBytes();
      _file.writeFromSync(bytes);
      placesBytes += bytes.length;
      places.clear();
    }
    while (group < 1 << bits) {
      group++;
      groups[group * 2] = words.length;
      groups[group * 2 + 1] = placesBytes;
    }
    parts['places'] = [placesFile, placesBytes];
    part('words', words.takeBytes());
    part('groups', _uint32(groups));

    final description = utf8.encode(
      jsonEncode({
        'about': about,
        'documents': [for (final document in documents) document._toJson()],
        'words': _words,
        'bits': bits,
        'parts': parts,
      }),
    );
    _file
      ..writeFromSync(description)
      ..writeFromSync(_uint32([description.length, _mark]))
      ..closeSync();
  }

  static Uint8List _uint32(List<int> numbers) {
    final bytes = ByteData(numbers.length * 4);
    for (var i = 0; i < numbers.length; i++) {
      bytes.setUint32(i * 4, numbers[i], Endian.little);
    }
    return bytes.buffer.asUint8List();
  }

  static void _addNumber(BytesBuilder out, int number) {
    while (number >= 0x80) {
      out.addByte(number & 0x7F | 0x80);
      number >>= 7;
    }
    out.addByte(number);
  }
}

/// Collects the places of words, which would take a lot of memory as objects.
class _Numbers {
  var _hashes = Uint32List(1024);
  var _values = Uint32List(1024);
  var _length = 0;

  void add(int hash, int passage, int use) {
    if (_length == _hashes.length) {
      _hashes = Uint32List(_length * 2)..setAll(0, _hashes);
      _values = Uint32List(_length * 2)..setAll(0, _values);
    }
    _hashes[_length] = hash;
    _values[_length++] = passage << _useBits | use;
  }

  /// Sorts by the hash, and returns how many different ones there are. Places
  /// of the same word stay in their order.
  int sort() {
    for (var shift = 0; shift < 32; shift += 11) {
      const size = 1 << 11;
      final starts = Uint32List(size + 1);
      for (var i = 0; i < _length; i++) {
        starts[(_hashes[i] >> shift & (size - 1)) + 1]++;
      }
      for (var i = 0; i < size; i++) {
        starts[i + 1] += starts[i];
      }
      final hashes = Uint32List(_length);
      final values = Uint32List(_length);
      for (var i = 0; i < _length; i++) {
        final to = starts[_hashes[i] >> shift & (size - 1)]++;
        hashes[to] = _hashes[i];
        values[to] = _values[i];
      }
      _hashes = hashes;
      _values = values;
    }
    var distinct = 0;
    for (var i = 0; i < _length; i++) {
      if (i == 0 || _hashes[i] != _hashes[i - 1]) distinct++;
    }
    return distinct;
  }

  void forEachWord(
    void Function(int hash, List<int> passages, List<int> uses) onWord,
  ) {
    var start = 0;
    while (start < _length) {
      final hash = _hashes[start];
      var end = start + 1;
      while (end < _length && _hashes[end] == hash) {
        end++;
      }
      onWord(
        hash,
        [for (var i = start; i < end; i++) _values[i] >> _useBits],
        [for (var i = start; i < end; i++) _values[i] & ((1 << _useBits) - 1)],
      );
      start = end;
    }
  }

  void clear() {
    _hashes = _values = Uint32List(0);
    _length = 0;
  }
}

/// Where a word is used.
class WordPlaces {
  final Uint32List passages;

  /// How it is used in each passage, see [timesUsed], [inTitle] and
  /// [inHeading].
  final Uint8List uses;

  const WordPlaces(this.passages, this.uses);

  /// How it is used in this [passage], or 0.
  int useIn(int passage) {
    var low = 0;
    var high = passages.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (passages[middle] < passage) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low < passages.length && passages[low] == passage ? uses[low] : 0;
  }
}

/// Finds words in an index. It may be a part of another file, such as the
/// package of an Android app.
class KnowledgeIndex {
  final RandomAccessFile _file;
  final int _offset;
  final List<IndexedDocument> documents;
  final Map<String, dynamic> about;

  /// Words in all passages together.
  final int words;
  final int _bits;
  final Map<String, dynamic> _parts;

  /// How many words each passage has, and whether a page starts with it.
  final Uint8List _lengths;

  KnowledgeIndex._(
    this._file,
    this._offset,
    Map<String, dynamic> json,
    this._lengths,
  ) : about = json['about'] as Map<String, dynamic>,
      documents = [
        for (final document in json['documents'] as List)
          IndexedDocument._fromJson(document as Map<String, dynamic>),
      ],
      words = json['words'] as int,
      _bits = json['bits'] as int,
      _parts = json['parts'] as Map<String, dynamic>;

  /// Opens the index in the file at [path], which starts at [offset] and has
  /// [length] bytes.
  ///
  /// Throws a [FormatException] when there is none.
  factory KnowledgeIndex.open(String path, {int offset = 0, int? length}) {
    final file = File(path).openSync();
    try {
      final end = offset + (length ?? file.lengthSync() - offset);
      if (end - offset < 8) throw const FormatException('Not an index');
      Uint8List read(int start, int length) {
        file.setPositionSync(start);
        final bytes = file.readSync(length);
        if (bytes.length < length) throw const FormatException('Cut off');
        return bytes;
      }

      final tail = ByteData.sublistView(read(end - 8, 8));
      final size = tail.getUint32(0, Endian.little);
      if (tail.getUint32(4, Endian.little) != _mark || size > end - offset) {
        throw const FormatException('Not an index');
      }
      final json =
          jsonDecode(utf8.decode(read(end - 8 - size, size)))
              as Map<String, dynamic>;
      final [start as int, bytes as int] =
          (json['parts'] as Map)['lengths'] as List;
      return KnowledgeIndex._(file, offset, json, read(offset + start, bytes));
    } catch (_) {
      file.closeSync();
      rethrow;
    }
  }

  void close() => _file.closeSync();

  int get passages => _lengths.length;

  /// About how many words a passage has.
  int lengthOf(int passage) => (_lengths[passage] & 0x7F) * 4 + 2;

  /// Whether a page starts with this passage.
  bool startsPage(int passage) => _lengths[passage] & 0x80 != 0;

  int get pages => documents.fold(0, (sum, document) => sum + document.pages);

  /// The number of the page that each passage is in.
  late final Uint32List pageNumbers = () {
    final result = Uint32List(passages);
    var page = -1;
    for (var i = 0; i < passages; i++) {
      if (startsPage(i)) page++;
      result[i] = page;
    }
    return result;
  }();

  IndexedDocument documentOf(int passage) => documents.firstWhere(
    (document) =>
        passage >= document.firstPassage && passage < document.endPassage,
  );

  /// Where the word with this [hash] is used, or null.
  WordPlaces? find(int hash) {
    final group = _bits == 0 ? 0 : hash >> (32 - _bits);
    final starts = _numbers('groups', group * 2, 4);
    final words = _read('words', starts[0], starts[2] - starts[0]);
    final rest = hash & (0xFFFFFFFF >> _bits);
    var at = 0;
    int next() {
      var number = 0;
      for (var shift = 0; ; shift += 7) {
        final byte = words[at++];
        number |= (byte & 0x7F) << shift;
        if (byte < 0x80) return number;
      }
    }

    var word = 0;
    var start = starts[1];
    while (at < words.length) {
      word += next();
      final count = next();
      final size = next();
      if (word == rest) return _places(start, size, count);
      if (word > rest) return null;
      start += size;
    }
    return null;
  }

  WordPlaces _places(int start, int size, int count) {
    final bytes = _read('places', start, size);
    final passages = Uint32List(count);
    final uses = Uint8List(count);
    var at = 0;
    var passage = -1;
    for (var i = 0; i < count; i++) {
      var number = 0;
      for (var shift = 0; ; shift += 7) {
        final byte = bytes[at++];
        number |= (byte & 0x7F) << shift;
        if (byte < 0x80) break;
      }
      passage += (number >> _useBits) + 1;
      passages[i] = passage;
      uses[i] = number & ((1 << _useBits) - 1);
    }
    return WordPlaces(passages, uses);
  }

  /// How many passages the page has that starts with [passage].
  int pageLength(int passage) {
    var end = passage + 1;
    while (end < passages && !startsPage(end)) {
      end++;
    }
    return end - passage;
  }

  /// Where the [passage] starts and ends in the text.
  (int, int) rangeOf(int passage) {
    final range = _numbers('passages', passage, 2);
    return (range[0], range[1]);
  }

  /// The first passage of the page that has this [passage].
  int pageOf(int passage) {
    while (passage > 0 && !startsPage(passage)) {
      passage--;
    }
    return passage;
  }

  /// The source and the title of the page that starts with this [passage].
  (String, String) titleOf(int passage) {
    final (start, end) = rangeOf(passage);
    final line = LineSplitter.split(
      utf8.decode(text(start, min(end, start + 400)), allowMalformed: true),
    ).first;
    // A document without headings has no titles.
    if (!line.startsWith('# ')) return ('', '');
    final title = headingText(line);
    for (final source in documentOf(passage).sources) {
      final name = source['name'] as String;
      if (title.startsWith('$name: ')) {
        return (name, title.substring(name.length + 2));
      }
    }
    return ('', title);
  }

  /// The headings above this [passage], and those that it starts with, without
  /// the title of the page. Also gives where its text starts after them.
  (List<String>, int) headingsOf(int passage) {
    final (pageStart, _) = rangeOf(pageOf(passage));
    final (start, end) = rangeOf(passage);
    final page = text(pageStart, end);
    final headings = List<String?>.filled(6, null);
    var inCode = false;
    var line = 0;
    var textStart = start - pageStart;
    while (line < page.length) {
      var lineEnd = page.indexOf(0x0A, line);
      if (lineEnd < 0) lineEnd = page.length;
      final fence = _fenceEnd(page, line, lineEnd);
      if (fence > 0) inCode = !_isBlank(page, fence, lineEnd) || !inCode;
      final level = inCode ? 0 : headingLevel(page, line, lineEnd);
      if (level > 0) {
        headings[level - 1] = headingText(
          utf8.decode(
            Uint8List.sublistView(page, line, lineEnd),
            allowMalformed: true,
          ),
        );
        headings.fillRange(level, 6, null);
      } else if (line >= textStart && !_isBlank(page, line, lineEnd)) {
        break;
      }
      line = lineEnd + 1;
      if (level > 0 && line > textStart) textStart = min(line, page.length);
    }
    return ([...headings.skip(1).nonNulls], pageStart + textStart);
  }

  /// The first passages of the pages with one of these [titleSums].
  Map<int, int> pagesTitled(Set<int> sums) {
    final [_, bytes as int] = _parts['titles'] as List;
    final titles = _numbers('titles', 0, bytes ~/ 4);
    return {
      for (var i = 0; i < titles.length; i += 2)
        if (sums.contains(titles[i])) titles[i + 1]: titles[i],
    };
  }

  final _blocks = <int, Uint8List>{};

  /// The text from [start] to [end].
  Uint8List text(int start, int end) {
    final result = BytesBuilder();
    for (var i = start ~/ _blockBytes; i * _blockBytes < end; i++) {
      final block = _blocks[i] ??= () {
        final range = _numbers('blocks', i, 2);
        _file.setPositionSync(_offset + range[0]);
        return zlib.decode(_file.readSync(range[1] - range[0])) as Uint8List;
      }();
      result.add(
        Uint8List.sublistView(
          block,
          max(0, start - i * _blockBytes),
          min(block.length, end - i * _blockBytes),
        ),
      );
    }
    return result.takeBytes();
  }

  Uint8List _read(String part, int start, int length) {
    final [offset as int, _] = _parts[part] as List;
    _file.setPositionSync(_offset + offset + start);
    return _file.readSync(length);
  }

  List<int> _numbers(String part, int first, int count) {
    final bytes = ByteData.sublistView(_read(part, first * 4, count * 4));
    return [
      for (var i = 0; i < count; i++) bytes.getUint32(i * 4, Endian.little),
    ];
  }
}

/// Where the pages in [text] start and end, and how many bytes of the title
/// name its source.
Iterable<(int, int, int)> _pages(
  Uint8List text,
  List<Uint8List> sources,
) sync* {
  bool startsWith(int at, Uint8List prefix) {
    if (at + prefix.length > text.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (text[at + i] != prefix[i]) return false;
    }
    return true;
  }

  var start = 0;
  var prefix = 0;
  var line = 0;
  var inCode = false;
  while (line < text.length) {
    var end = text.indexOf(0x0A, line);
    if (end < 0) end = text.length;
    final fence = _fenceEnd(text, line, end);
    if (fence > 0) inCode = !_isBlank(text, fence, end) || !inCode;
    if (!inCode && headingLevel(text, line, end) == 1) {
      final source = sources.indexWhere((name) => startsWith(line + 2, name));
      if (source >= 0 || sources.isEmpty) {
        if (line > start && (prefix > 0 || sources.isEmpty)) {
          yield (start, line, prefix);
        }
        start = line;
        prefix = source < 0 ? 0 : sources[source].length + 2;
      }
    }
    line = end + 1;
  }
  if (start < text.length && (prefix > 0 || sources.isEmpty)) {
    yield (start, text.length, prefix);
  }
}

bool _isBlank(Uint8List bytes, int start, int end) {
  for (var i = start; i < end; i++) {
    if (bytes[i] > 0x20) return false;
  }
  return true;
}

/// Where the marks of a code fence such as ```` ```dart ```` end, or 0.
int _fenceEnd(Uint8List bytes, int start, int end) {
  while (start < end && bytes[start] == 0x20) {
    start++;
  }
  final isFence =
      end - start >= 3 &&
      bytes[start] == 0x60 &&
      bytes[start + 1] == 0x60 &&
      bytes[start + 2] == 0x60;
  return isFence ? start + 3 : 0;
}

/// The level of a Markdown heading such as `## Title`, or 0 for other lines.
int headingLevel(Uint8List bytes, int start, int end) {
  var level = 0;
  while (start + level < end && bytes[start + level] == 0x23) {
    level++;
  }
  final isHeading =
      level >= 1 &&
      level <= 6 &&
      start + level < end &&
      bytes[start + level] == 0x20;
  return isHeading ? level : 0;
}

/// Numbers for the names in a title, which are equal for names with the same
/// words. `Cross-site scripting (XSS)` and `Myocardial infarction (also Heart
/// attack, MI)` have several names.
Set<int> titleSums(String title) {
  final others = _otherNames.firstMatch(title);
  return {
    for (final name in [
      title.split(' (').first,
      ?others?[1],
      ...?others?[2]?.split(','),
    ])
      _sumOf(name),
  }..remove(0);
}

int _sumOf(String name) {
  var sum = 0;
  forEachWord(utf8.encode(name), (hash, _, _) {
    if (!commonWords.contains(hash)) sum = (sum + hash) & 0xFFFFFFFF;
  });
  return sum;
}

final _otherNames = RegExp(r'\((?:([A-Z][A-Za-z0-9/+-]{1,9})|also ([^()]+))\)');

/// The words of a heading such as `## Title ##`.
String headingText(String line) =>
    line.replaceAll(RegExp(r'^#+\s*|[\s#]+$'), '');
