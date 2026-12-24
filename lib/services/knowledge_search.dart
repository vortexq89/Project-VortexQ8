import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// A part of a document that may help to answer a question.
class KnowledgePassage {
  final String document;

  /// The headings above the passage, such as `Persistence › Services`.
  final String section;
  final String text;

  const KnowledgePassage({
    required this.document,
    required this.section,
    required this.text,
  });
}

/// Passages end at the first blank line after this many bytes.
const _passageBytes = 800;
const _maxPassageBytes = 1600;

/// How much of the question a passage must cover, counting rare words more.
///
/// Questions with only one or two words must be covered completely.
const _minCoverage = 0.5;

/// A file with more passages than this has the words of almost any question
/// somewhere, so a passage has to be about them there: its score must be this
/// many times the weight of the question, or more for one or two words.
const _largeFile = 1000;
const _minFit = 1.1;
const _minFitOfFewWords = 1.4;

/// A question with fewer words about its subject is looked up together with the
/// question before it, because "How do I remove it?" is about something that
/// was named earlier.
const _fewWords = 3;

/// Long questions also describe the situation, and no passage is about all of
/// that. It is enough when a passage covers as much as in a question with this
/// many words.
const _manyWords = 5;

/// More words than this are not looked up. They would take a lot of memory.
const _maxWords = 32;

/// Common words that say little about the subject of a question.
final _commonWords = {
  for (final word
      in 'a about all also am an and any anything are as at be been between but '
              'could did do does doing don else even every explain for from '
              'get give good had has have hello help here hey hi how i if in '
              'into is it its just know let like look lot made make many me '
              'mean more most much my need no not now of off ok on one only or '
              'other our out over please re same say see should show so some '
              'something tell than thank thanks that the their them then there '
              'these they thing this those to today too up us use used using ve '
              'very want was way we were what when where which while who why '
              'will with work would write yes you your '
              // How to answer, rather than what about.
              'again another answer arabic brief briefly bullet chinese '
              'continue detail detailed english exactly example five four '
              'french german hindi italian japanese korean longer paragraph '
              'portuguese question reply rewrite russian sentence short '
              'shorter shortly simpler simply spanish stopped sure three '
              'translate translation turkish two'
          .split(' '))
    _hashWord(utf8.encode(word)),
};

/// Words about a file that the user attached and what to do with it, as in
/// "What is the main point of this text?". They only look like a subject.
final _wordsAboutFiles = {
  for (final word
      in 'abstract article attached attachment author book bug change chapter '
              'check code comment conclusion content convert correct correctly '
              'date describe description document edit email error extract fact '
              'feedback file find finding first fix formal friendly function '
              'gist grammar headline idea identify image important improve '
              'improvement issue language last letter line list '
              'main mean meaning mention mentioned message method mistake name '
              'note number opinion optimise optimize outline overview page '
              'paper part pdf phrase picture point polite problem professional '
              'program quote read refactor report review script second section '
              'source spelling statement story style subject suggest '
              'suggestion summarise summarize summary table takeaway test text '
              'think third title tldr tone topic typo understand unit version '
              'word wording written wrong wrote'
          .split(' '))
    _hashWord(utf8.encode(word)),
};

/// How names in code are often written, such as `CreateFile` or `ntdll_32`.
final _nameInCode = RegExp(r'[a-z][A-Z]|[A-Za-z]\d|\w_\w');

/// Words that point to something said before.
final _pointers = {
  for (final word in 'it its one ones that them these they this those'.split(
    ' ',
  ))
    _hashWord(utf8.encode(word)),
};

/// Words that often do, as in "And in Python?" or "Explain the last step".
final _links = {
  for (final word in 'also and but instead so the then'.split(' '))
    _hashWord(utf8.encode(word)),
};

/// Finds the [count] passages in the text files at [paths] that fit
/// [question] best, or none when nothing fits well. The questions [earlier] in
/// the chat help when this one is only understood together with them. When the
/// chat [hasFiles], a question is often only about them.
///
/// Every search reads the files, which takes a moment but needs no index and
/// keeps no text in memory. It blocks, so run it in another isolate.
List<KnowledgePassage> searchKnowledge(
  List<String> paths,
  String question, {
  List<String> earlier = const [],
  bool hasFiles = false,
  int count = 3,
}) {
  final terms = <int, int>{};
  final others = <int>{};
  void addWords(String text) => _forEachWord(utf8.encode(text), (hash, _) {
    if (_commonWords.contains(hash)) {
      others.add(hash);
    } else if (hasFiles && _wordsAboutFiles.contains(hash)) {
      return;
    } else if (terms.length < _maxWords) {
      terms.putIfAbsent(hash, () => terms.length);
    }
  });

  addWords(question);
  final ownTerms = terms.length;
  if (ownTerms == 0 || count <= 0) return const [];
  final pointsBack = others.any(_pointers.contains);
  final mayPointBack = others.any(_links.contains);
  for (final text in earlier.reversed) {
    if (terms.length >= _fewWords) break;
    addWords(text);
  }

  // One word is rarely a subject in a chat about a file, as in "Is it safe?"
  final fewest = hasFiles && !question.contains(_nameInCode) ? 2 : 1;
  final termCounts = {
    if (!pointsBack && !mayPointBack) ownTerms,
    terms.length,
    if (!pointsBack) ownTerms,
  }..removeWhere((termCount) => termCount < fewest);
  if (termCounts.isEmpty) return const [];

  final scan = _Scan(terms);
  for (final (i, path) in paths.indexed) {
    scan.read(i, File(path).readAsBytesSync());
  }
  for (final termCount in termCounts) {
    final found = scan.best(count, termCount);
    if (found.isNotEmpty) {
      return [for (final match in found) _load(paths[match.file], match)];
    }
  }
  return const [];
}

KnowledgePassage _load(String path, _Match match) {
  final file = File(path).openSync();
  try {
    String read((int, int) range) {
      file.setPositionSync(range.$1);
      return utf8.decode(
        file.readSync(range.$2 - range.$1),
        allowMalformed: true,
      );
    }

    return KnowledgePassage(
      document: documentName(path),
      section: [
        for (final heading in match.headings)
          read(heading).replaceAll(RegExp(r'^#+\s*|[\s#]+$'), ''),
      ].join(' › '),
      text: read((match.start, match.end)).trim(),
    );
  } finally {
    file.closeSync();
  }
}

/// The name of the file that the user added, which is stored with `.txt`.
String documentName(String path) {
  final name = path.split(Platform.pathSeparator).last;
  return name.endsWith('.txt') ? name.substring(0, name.length - 4) : name;
}

/// A passage with at least one word of the question.
class _Match {
  final int file;
  final int start;
  final int end;
  final int words;
  final List<(int, int)> headings;

  /// How often each word of the question is used.
  final Uint16List counts;

  _Match(
    this.file,
    this.start,
    this.end,
    this.words,
    this.headings,
    this.counts,
  );
}

/// Splits files into passages and counts the words of the question in them.
class _Scan {
  final Map<int, int> terms;
  final matches = <_Match>[];
  final largeFiles = <int>{};
  var passages = 0;
  var totalWords = 0;

  _Scan(this.terms);

  void read(int file, Uint8List bytes) {
    // The current heading of each level, with the question words it has.
    final headings = List<((int, int), Uint16List)?>.filled(6, null);
    var counts = Uint16List(terms.length);
    var words = 0;
    var start = 0;
    var inCode = false;
    final passagesBefore = passages;

    void close(int end) {
      if (words > 0) {
        passages++;
        totalWords += words;
        for (final heading in headings.nonNulls) {
          for (var i = 0; i < counts.length; i++) {
            counts[i] += 2 * heading.$2[i];
          }
        }
        if (counts.any((count) => count > 0)) {
          matches.add(
            _Match(file, start, end, words, [
              for (final heading in headings.nonNulls) heading.$1,
            ], counts),
          );
          counts = Uint16List(terms.length);
        }
      }
      words = 0;
      start = end;
    }

    var line = 0;
    while (line < bytes.length) {
      var end = bytes.indexOf(0x0A, line);
      if (end < 0) end = bytes.length;

      final fence = _fenceEnd(bytes, line, end);
      if (fence > 0) {
        // A fence that names a language always starts code, even when the
        // fence before it was never closed.
        inCode = !_isBlank(bytes, fence, end) || !inCode;
      }
      final level = inCode ? 0 : _headingLevel(bytes, line, end);
      if (level > 0) {
        close(line);
        final found = Uint16List(terms.length);
        _forEachWord(
          bytes,
          (hash, _) {
            final term = terms[hash];
            if (term != null) found[term]++;
          },
          line,
          end,
        );
        headings[level - 1] = ((line, end), found);
        headings.fillRange(level, 6, null);
        start = end;
      } else {
        final isBlank = _isBlank(bytes, line, end);
        if (isBlank && line - start >= _passageBytes ||
            words > 0 && end - start > _maxPassageBytes) {
          close(line);
        }
        if (!isBlank) {
          _forEachWord(
            bytes,
            (hash, wordEnd) {
              words++;
              final term = terms[hash];
              if (term != null) counts[term]++;
              // Some files have a whole chapter in one line.
              if (wordEnd - start > _maxPassageBytes) close(wordEnd);
            },
            line,
            end,
          );
        }
      }
      line = end + 1;
    }
    close(bytes.length);
    if (passages - passagesBefore > _largeFile) largeFiles.add(file);
  }

  /// Ranks the matches with BM25, which favors rare words and short passages.
  /// Only looks at the first [termCount] words.
  List<_Match> best(int count, int termCount) {
    if (matches.isEmpty) return const [];
    final weights = [
      for (var i = 0; i < termCount; i++)
        () {
          final found = matches.where((match) => match.counts[i] > 0).length;
          return log(1 + (passages - found + 0.5) / (found + 0.5));
        }(),
    ];
    final hasFewWords = termCount < _fewWords;
    final weight =
        weights.reduce((a, b) => a + b) * min(1, _manyWords / termCount);
    final minCovered = (hasFewWords ? 0.99 : _minCoverage) * weight;
    final minScore = (hasFewWords ? _minFitOfFewWords : _minFit) * weight;
    final averageWords = totalWords / passages;

    final scores = <(double, _Match)>[];
    for (final match in matches) {
      var score = 0.0;
      var covered = 0.0;
      final length = 0.3 + 0.9 * match.words / averageWords;
      for (var i = 0; i < weights.length; i++) {
        final used = match.counts[i];
        if (used == 0) continue;
        covered += weights[i];
        score += weights[i] * used * 2.2 / (used + length);
      }
      if (covered >= minCovered &&
          (score >= minScore || !largeFiles.contains(match.file))) {
        scores.add((score, match));
      }
    }
    scores.sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final (_, match) in scores.take(count)) match];
  }
}

int _hashWord(List<int> word) {
  var result = 0;
  _forEachWord(word, (hash, _) => result = hash);
  return result;
}

/// Calls [onWord] with a hash of each word in UTF-8 text and where it ends.
///
/// Ignores the case of Latin letters, and an `s` at the end of longer words.
void _forEachWord(
  List<int> bytes,
  void Function(int hash, int end) onWord, [
  int start = 0,
  int? end,
]) {
  const seed = 0x811C9DC5;
  final stop = end ?? bytes.length;
  var hash = seed;
  var shorter = seed; // The hash without the last letter
  var length = 0;
  var last = 0;
  var i = start;
  while (i <= stop) {
    var byte = i < stop ? bytes[i] : 0x20;
    if (byte >= 0x41 && byte <= 0x5A) byte |= 0x20;
    // Dashes, quotes and bullets are three bytes that start with E2 80.
    final isPunctuation = byte == 0xE2 && i + 2 < stop && bytes[i + 1] == 0x80;
    final isLetter =
        !isPunctuation &&
        (byte >= 0x61 && byte <= 0x7A ||
            byte >= 0x30 && byte <= 0x39 ||
            byte == 0x5F ||
            byte >= 0x80);
    if (isLetter) {
      shorter = hash;
      // The last two letters, to tell "class" from "files".
      last = (last & 0xFF) << 8 | byte;
      hash = ((hash ^ byte) * 0x01000193) & 0xFFFFFFFF;
      length++;
    } else if (length > 0) {
      final isPlural = length > 3 && last & 0xFF == 0x73 && last >> 8 != 0x73;
      onWord(isPlural ? shorter : hash, i);
      hash = seed;
      length = 0;
      last = 0;
    }
    i += isPunctuation ? 3 : 1;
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
int _headingLevel(Uint8List bytes, int start, int end) {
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
