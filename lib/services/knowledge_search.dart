import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'knowledge_index.dart';
import 'knowledge_question.dart';
import 'knowledge_words.dart';

/// An index to search, which may be a part of another file.
class KnowledgeFile {
  final String path;
  final int offset;
  final int? length;

  /// The documents in it that are switched off, by their place in the index.
  final Set<int> leftOut;

  /// The documents that likely have the best answer.
  final Set<int> preferred;

  const KnowledgeFile(
    this.path, {
    this.offset = 0,
    this.length,
    this.leftOut = const {},
    this.preferred = const {},
  });

  KnowledgeIndex open() =>
      KnowledgeIndex.open(path, offset: offset, length: length);
}

/// A part of a document that may help to answer a question.
class KnowledgePassage {
  final String document;

  /// Who wrote the page, such as `Python`, or empty for the user's own files.
  final String source;

  /// The title and the headings above the passage, such as
  /// `Persistence › Services`.
  final String section;
  final String text;

  /// Where its page is, for [readKnowledgePage].
  final KnowledgeFile file;
  final int page;

  const KnowledgePassage({
    required this.document,
    required this.source,
    required this.section,
    required this.text,
    required this.file,
    required this.page,
  });
}

/// The whole page that has a [passage], without its title.
String readKnowledgePage(KnowledgePassage passage) {
  final index = passage.file.open();
  try {
    final end = passage.page + index.pageLength(passage.page);
    final (_, start) = index.headingsOf(passage.page);
    return utf8.decode(
      index.text(start, index.rangeOf(end - 1).$2),
      allowMalformed: true,
    );
  } finally {
    index.close();
  }
}

/// Finds up to [count] pages in [files] for someone who looks for [words].
List<KnowledgePassage> browseKnowledge(
  List<KnowledgeFile> files,
  String words, {
  int count = 30,
}) {
  final question = KnowledgeQuestion.forWords(words);
  if (question.words.isEmpty) return const [];
  final search = _Search(files);
  try {
    return search.browse(question, count);
  } finally {
    search.close();
  }
}

/// Finds the passages in [files] that fit [question] best, with [bytes] of text
/// in all, or none when nothing fits well. The questions [earlier] in the chat
/// and the last [answer] help when this one is only understood together with
/// them. When the chat [hasFiles], a question is often only about them.
///
/// Like the functions below, it reads files and blocks, so run it in another
/// isolate.
List<KnowledgePassage> searchKnowledge(
  List<KnowledgeFile> files,
  String question, {
  List<String> earlier = const [],
  String answer = '',
  bool hasFiles = false,
  int bytes = 3600,
}) {
  final readings = KnowledgeQuestion.readings(
    question,
    earlier: earlier,
    answer: answer,
    hasFiles: hasFiles,
  );
  if (readings.isEmpty || bytes <= 0) return const [];
  final search = _Search(files);
  try {
    for (final reading in readings) {
      final found = search.run(reading, bytes);
      if (reading.compared.isNotEmpty && !search.hasAllInTitle) {
        // A page about each of them helps more than one that names both.
        final parts = [
          for (final part in reading.compared)
            search.run(part, bytes ~/ reading.compared.length),
        ];
        if (parts.every((part) => part.isNotEmpty)) {
          return [for (final part in parts) ...part];
        }
      }
      if (found.isNotEmpty) return found;
    }
    return const [];
  } finally {
    search.close();
  }
}

/// Only so many passages are read to compare them closely.
const _candidates = 64;

/// A file with more passages than this has the words of almost any question
/// somewhere, so a passage must also be about them.
const _largeFile = 1000;

/// Shorter ones are mostly the end of a table or a list of links.
const _fewestWords = 12;

/// A passage grows up to this size with the text around it.
const _longestExtract = 2400;

/// A passage in one of the files.
class _Candidate {
  final int file;
  final int passage;

  /// How well its words fit, without reading it.
  final double score;

  /// How each word of the question is used, see [WordPlaces.uses].
  final List<int> uses;

  /// The words of the question that are its whole title.
  final _Run? title;

  _Candidate(this.file, this.passage, this.score, this.uses, [this.title]);

  double total = 0;
  bool fits = false;
}

/// Words of the question that follow each other.
class _Run {
  final double weight;

  /// Whether it has a name of something in code.
  final bool isCode;

  const _Run(this.weight, {required this.isCode});
}

class _Search {
  final List<KnowledgeFile> files;
  final List<KnowledgeIndex> indexes;
  late final passages = indexes.fold(0, (sum, index) => sum + index.passages);
  late final averageWords =
      indexes.fold(0, (sum, index) => sum + index.words) / max(1, passages);

  _Search(this.files) : indexes = [for (final file in files) file.open()];

  void close() {
    for (final index in indexes) {
      index.close();
    }
  }

  final _places = <int, List<WordPlaces?>>{};

  /// Where a word is used in each file.
  List<WordPlaces?> _find(int hash) =>
      _places[hash] ??= [for (final index in indexes) index.find(hash)];

  int _count(int hash) => _find(
    hash,
  ).fold(0, (sum, places) => sum + (places?.passages.length ?? 0));

  /// Rare words say more.
  double _weight(int count) =>
      log(1 + (passages - count + 0.5) / (count + 0.5));

  /// Whether the best passage of the last run has all subjects of the question
  /// in the headings above it.
  bool hasAllInTitle = false;

  List<KnowledgePassage> run(KnowledgeQuestion question, int bytes) {
    final (terms, ranked) = _ranked(question);
    final best = ranked.where((candidate) => candidate.fits).toList();
    hasAllInTitle =
        best.isNotEmpty &&
        terms.indexed.every(
          (term) =>
              !term.$2.word.isSubject ||
              best.first.uses[term.$1] & (inTitle | inHeading) != 0,
        );
    return _load(best, bytes);
  }

  /// The best passage of each page, also of those that only fit a little.
  List<KnowledgePassage> browse(KnowledgeQuestion question, int count) {
    final (_, ranked) = _ranked(question);
    final pages = <(int, int), _Extract>{};
    for (final candidate in ranked) {
      final index = indexes[candidate.file];
      final page = index.pageOf(candidate.passage);
      pages.putIfAbsent((
        candidate.file,
        page,
      ), () => _Extract(candidate.file, page, candidate.passage, 0));
      if (pages.length == count) break;
    }
    return [for (final extract in pages.values) _read(extract)];
  }

  /// The words of the question, and the passages that may answer it, with the
  /// best one first.
  (List<_Term>, List<_Candidate>) _ranked(KnowledgeQuestion question) {
    if (passages == 0) return (const [], const []);
    final terms = [for (final word in question.words) _termOf(word)];
    final runs = _runsOf(terms);
    final found = [
      for (var i = 0; i < files.length; i++) ..._rank(i, terms, runs),
    ];
    for (final candidate in found) {
      _compare(candidate, terms, question);
    }
    return (terms, found..sort((a, b) => b.total.compareTo(a.total)));
  }

  /// The parts of the question that may be the title of a page, such as
  /// `french revolution`, by their [titleSums].
  static Map<int, _Run> _runsOf(List<_Term> terms) {
    final result = <int, _Run>{};
    for (var i = 0; i < terms.length; i++) {
      var sums = {0};
      var weight = 0.0;
      for (var j = i; j < terms.length && j < i + 6; j++) {
        final word = terms[j].word;
        if (j > i && word.position > terms[j - 1].word.position + 3) break;
        sums = {
          for (final sum in sums) ...[
            (sum + word.hash) & 0xFFFFFFFF,
            if (word.longForm.isNotEmpty)
              word.longForm.fold(sum, (a, b) => (a + b) & 0xFFFFFFFF),
          ],
          if (j == i + 1 && word.joined != 0) word.joined,
        };
        weight += terms[j].score;
        if (!terms.sublist(i, j + 1).any((term) => term.word.isSubject)) {
          continue;
        }
        final run = _Run(
          weight,
          isCode: terms.sublist(i, j + 1).any((term) => term.word.isCode),
        );
        for (final sum in sums) {
          final known = result[sum];
          if (known == null || known.weight < weight) result[sum] = run;
        }
      }
    }
    return result;
  }

  _Term _termOf(QuestionWord word) {
    if (word.isSubject && _count(word.hash) == 0) word = _corrected(word);
    final places = [
      for (var i = 0; i < files.length; i++)
        [
          _find(word.hash)[i] ?? _nowhere,
          if (word.longForm.isNotEmpty)
            _together([for (final hash in word.longForm) _find(hash)[i]]),
          if (word.joined != 0) _find(word.joined)[i] ?? _nowhere,
        ].reduce(_either),
    ];
    final count = places.fold(0, (sum, place) => sum + place.passages.length);
    return _Term(word, places, _weight(count));
  }

  /// The word that is written almost like [word] and used most, for those who
  /// mistype.
  QuestionWord _corrected(QuestionWord word) {
    final text = word.text;
    if (text.length < 5 || !_onlyLetters.hasMatch(text)) return word;
    if (word.longForm.isNotEmpty || _count(word.joined) > 0) return word;
    var best = word.hash;
    var bestCount = 2;
    void consider(String other) {
      final hash = hashWord(other);
      final count = _count(hash);
      if (count > bestCount) {
        best = hash;
        bestCount = count;
      }
    }

    for (var i = 0; i <= text.length; i++) {
      final before = text.substring(0, i);
      final after = text.substring(i);
      if (after.isNotEmpty) consider(before + after.substring(1));
      if (after.length > 1) {
        consider(before + after[1] + after[0] + after.substring(2));
      }
      for (var letter = 0x61; letter <= 0x7A; letter++) {
        final other = String.fromCharCode(letter);
        consider(before + other + after);
        if (after.isNotEmpty) consider(before + other + after.substring(1));
      }
    }
    return word.writtenAs(best);
  }

  static final _onlyLetters = RegExp(r'^[a-z]+$');
  static final _nowhere = WordPlaces(Uint32List(0), Uint8List(0));

  /// The passages that have all [words].
  static WordPlaces _together(List<WordPlaces?> words) {
    if (words.contains(null)) return _nowhere;
    var result = words.first!;
    for (final next in words.skip(1).nonNulls) {
      final passages = <int>[];
      final uses = <int>[];
      var j = 0;
      for (var i = 0; i < result.passages.length; i++) {
        final passage = result.passages[i];
        while (j < next.passages.length && next.passages[j] < passage) {
          j++;
        }
        if (j == next.passages.length) break;
        if (next.passages[j] != passage) continue;
        final (a, b) = (result.uses[i], next.uses[j]);
        passages.add(passage);
        uses.add(a & b & 3 | min(a >> 2, b >> 2) << 2);
      }
      result = WordPlaces(
        Uint32List.fromList(passages),
        Uint8List.fromList(uses),
      );
    }
    return result;
  }

  /// The passages that have [a] or [b].
  static WordPlaces _either(WordPlaces a, WordPlaces b) {
    if (a.passages.isEmpty) return b;
    if (b.passages.isEmpty) return a;
    final passages = <int>[];
    final uses = <int>[];
    var i = 0;
    var j = 0;
    while (i < a.passages.length || j < b.passages.length) {
      final left = i < a.passages.length ? a.passages[i] : 0xFFFFFFFF;
      final right = j < b.passages.length ? b.passages[j] : 0xFFFFFFFF;
      passages.add(min(left, right));
      var use = 0;
      if (left <= right) use = a.uses[i++];
      if (right <= left) {
        final other = b.uses[j++];
        use = (use | other) & 3 | max(use >> 2, other >> 2) << 2;
      }
      uses.add(use);
    }
    return WordPlaces(Uint32List.fromList(passages), Uint8List.fromList(uses));
  }

  /// The passages of a file that have the most of the question, and the pages
  /// that have a part of it as their title.
  ///
  /// Uses BM25, which favours rare words and short passages, and counts titles
  /// and headings more.
  Iterable<_Candidate> _rank(int file, List<_Term> terms, Map<int, _Run> runs) {
    final index = indexes[file];
    final scores = Float32List(index.passages);
    final pages = index.pageNumbers;
    final pageScores = Float32List(index.pages);
    for (final term in terms) {
      final places = term.places[file];
      var lastPage = -1;
      for (var i = 0; i < places.passages.length; i++) {
        final passage = places.passages[i];
        final use = places.uses[i];
        final times =
            timesUsed(use) +
            (use & inTitle != 0 ? 3 : 0) +
            (use & inHeading != 0 ? 2 : 0);
        final length = 0.3 + 0.9 * index.lengthOf(passage) / averageWords;
        scores[passage] += term.score * times * 2.2 / (times + length);
        final page = pages[passage];
        if (page != lastPage) {
          lastPage = page;
          pageScores[page] += term.score;
        }
      }
    }
    double scoreOf(int passage) =>
        scores[passage] + 0.3 * pageScores[pages[passage]];

    _Candidate candidate(int passage, [_Run? title]) => _Candidate(
      file,
      passage,
      scoreOf(passage),
      [for (final term in terms) term.places[file].useIn(passage)],
      title,
    );

    final titled = <int, _Run>{};
    index.pagesTitled(runs.keys.toSet()).forEach((passage, sum) {
      titled[passage] = runs[sum]!;
    });
    final best = <int>[];
    final bestScores = <double>[];
    final leftOut = files[file].leftOut;
    for (final (i, document) in index.documents.indexed) {
      if (leftOut.contains(i)) {
        titled.removeWhere(
          (passage, _) =>
              passage >= document.firstPassage && passage < document.endPassage,
        );
        continue;
      }
      for (var p = document.firstPassage; p < document.endPassage; p++) {
        if (scores[p] == 0) continue;
        if (index.lengthOf(p) < _fewestWords && !index.startsPage(p)) continue;
        final score = scoreOf(p);
        if (best.length == _candidates && score <= bestScores.last) continue;
        var at = best.length;
        while (at > 0 && bestScores[at - 1] < score) {
          at--;
        }
        best.insert(at, p);
        bestScores.insert(at, score);
        if (best.length > _candidates) {
          best.removeLast();
          bestScores.removeLast();
        }
      }
    }

    final bestTitled = titled.entries.toList()
      ..sort((a, b) => b.value.weight.compareTo(a.value.weight));
    return [
      for (final passage in best)
        candidate(passage, titled[index.pageOf(passage)]),
      for (final MapEntry(key: passage, value: run) in bestTitled.take(
        _candidates ~/ 2,
      ))
        if (!best.contains(passage)) candidate(passage, run),
    ];
  }

  /// Reads a passage to see how well its words fit together.
  void _compare(
    _Candidate candidate,
    List<_Term> terms,
    KnowledgeQuestion question,
  ) {
    final index = indexes[candidate.file];

    // Where each word of the question is, counted in words
    final positions = [for (final _ in terms) <int>[]];
    var position = 0;
    void look(List<int> text) => forEachWord(text, (hash, _, _) {
      position++;
      for (var t = 0; t < terms.length; t++) {
        if (terms[t].word.matches(hash)) positions[t].add(position);
      }
    });

    final page = index.pageOf(candidate.passage);
    final (source, title) = index.titleOf(page);
    look(utf8.encode(title));
    final titleEnd = position;
    position += 20;
    final (start, end) = index.rangeOf(candidate.passage);
    look(index.text(start, end));

    var all = 0.0;
    var inTitle = 0.0;
    for (final (t, term) in terms.indexed) {
      all += term.score;
      if (positions[t].any((position) => position <= titleEnd)) {
        inTitle += term.score;
      }
    }

    // Words that follow each other in the question should do so here.
    var phrases = 0.0;
    for (var t = 1; t < terms.length; t++) {
      final gap = terms[t].word.position - terms[t - 1].word.position;
      final isNear = positions[t].any(
        (b) => positions[t - 1].any((a) => b >= a && b - a <= gap + 1),
      );
      if (isNear) phrases += min(terms[t].score, terms[t - 1].score);
    }

    final run = candidate.title;
    final titleFit = run != null ? 1.0 : _titleFit(title, terms);
    if (run != null) inTitle = max(inTitle, run.weight);
    final titleScore = inTitle * titleFit * titleFit;
    final isStart = index.startsPage(candidate.passage);
    // Long pages are mostly about well-known subjects.
    final pageLength = index.pageLength(page);
    final isPreferred = _isPreferred(candidate);
    final isNarrow =
        !isPreferred &&
        index.documentOf(candidate.passage).narrowSources.contains(source);
    candidate
      ..total =
          candidate.score +
          0.5 * phrases +
          titleScore +
          (run != null ? 0.05 * all * log(1 + min(pageLength, 30)) : 0) +
          (run != null && isStart && (question.asksWhatItIs || run.isCode)
              ? 0.6 * run.weight
              : 0)
      ..total *= isPreferred
          ? 1.2
          : isNarrow
          ? 0.7
          : 1
      ..fits =
          run != null && run.isCode ||
          _fits(
            [
              for (final (t, term) in terms.indexed)
                if (term.word.isSubject) (term, candidate.uses[t]),
            ],
            title: titleScore / all,
            phrases: phrases / all,
            run: run?.weight ?? 0,
            isLarge: index.passages > _largeFile,
            isNarrow: isNarrow,
          );
  }

  bool _isPreferred(_Candidate candidate) {
    final preferred = files[candidate.file].preferred;
    if (preferred.isEmpty) return false;
    final index = indexes[candidate.file];
    final document = index.documentOf(candidate.passage);
    return preferred.contains(index.documents.indexOf(document));
  }

  /// How much of the words in [title] are in the question.
  static double _titleFit(String title, List<_Term> terms) {
    final words = <int>{};
    final text = utf8.encode(title.split(' (').first);
    bool isAsked(int hash) => terms.any((term) => term.word.matches(hash));
    forEachWord(text, (hash, _, _) => words.add(hash));
    words.removeAll(commonWords);
    if (!words.any(isAsked)) {
      // Such as TweenService
      words.clear();
      forEachPartOfNames(text, words.add);
    }
    if (words.isEmpty) return 0;
    return words.where(isAsked).length / words.length;
  }

  /// Whether a passage is likely about the question, and does not have some of
  /// its words by chance.
  static bool _fits(
    List<(_Term, int)> subjects, {
    required double title,
    required double phrases,
    required double run,
    required bool isLarge,
    required bool isNarrow,
  }) {
    // In a heading or more than once
    bool isUsed(int use) => use & (inTitle | inHeading) != 0 || use >> 2 > 1;
    if (subjects.length == 1) {
      final (term, use) = subjects.first;
      return !isLarge || title > 0.5 || isUsed(use) && term.weight > 4.5;
    }
    var all = 0.0;
    var found = 0.0;
    var marked = 0.0;
    var rarest = 0.0;
    var rarestMissing = 0.0;
    for (final (term, use) in subjects) {
      all += term.weight;
      if (use == 0) {
        rarestMissing = max(rarestMissing, term.weight);
        continue;
      }
      found += term.weight;
      rarest = max(rarest, term.weight);
      if (use & (inTitle | inHeading) != 0) marked += term.weight;
    }
    final share = found / all;
    if (!isLarge) return share >= (subjects.length == 2 ? 0.99 : 0.5);
    // Names in code are what a long question is about.
    final names = subjects.where(
      (subject) => subject.$1.word.isCode && subject.$1.weight > 6,
    );
    if (names.isNotEmpty &&
        names.every(
          (name) => isUsed(name.$2) || name.$2 != 0 && name.$1.weight > 9,
        )) {
      return true;
    }
    // The whole page is about a main part of the question.
    final isLong = subjects.length > 2;
    if (run >= 6 && run >= 0.45 * all) return true;
    if (isLong && run >= 8 && share >= 0.35) return true;
    if (run >= 3.5 && share >= 0.7) return true;
    if (share < 0.5) return false;
    final strength =
        0.6 * share + 0.4 * marked / all + 0.3 * title + 0.5 * phrases;
    if (strength >= 0.75) return true;
    // A long question has words that are in no answer. But several rare ones
    // are seldom together by chance.
    return isLong &&
        (!isNarrow || marked >= 4.4) &&
        rarest >= max(4.4, 0.7 * rarestMissing) &&
        (strength >= 0.65 || strength >= 0.45 && found >= 14);
  }

  /// Reads the best passages, together with the text around them.
  List<KnowledgePassage> _load(List<_Candidate> best, int bytes) {
    final extracts = <_Extract>[];
    var left = bytes;
    for (final candidate in best) {
      if (left < passageBytes ~/ 2) break;
      if (candidate.total < 0.6 * best.first.total) break;
      final index = indexes[candidate.file];
      final passage = candidate.passage;
      final page = index.pageOf(passage);
      final samePage = extracts.where(
        (extract) => extract.file == candidate.file && extract.page == page,
      );
      if (samePage.any((extract) => extract.has(passage))) continue;
      final (start, end) = index.rangeOf(passage);
      final beside = samePage
          .where(
            (extract) =>
                (extract.end == passage || extract.first == passage + 1) &&
                extract.bytes + end - start <= _longestExtract,
          )
          .firstOrNull;
      if (beside != null) {
        beside
          ..first = min(beside.first, passage)
          ..end = max(beside.end, passage + 1)
          ..bytes += end - start;
      } else if (samePage.length < 2) {
        extracts.add(_Extract(candidate.file, page, passage, end - start));
      } else {
        continue;
      }
      left -= end - start;
    }

    // The text after a passage often goes on with the same.
    for (final extract in extracts) {
      final index = indexes[extract.file];
      while (extract.end < index.passages && !index.startsPage(extract.end)) {
        final (start, end) = index.rangeOf(extract.end);
        if (end - start > left ||
            extract.bytes + end - start > _longestExtract) {
          break;
        }
        if (extracts.any(
          (other) => other.file == extract.file && other.has(extract.end),
        )) {
          break;
        }
        extract
          ..end += 1
          ..bytes += end - start;
        left -= end - start;
      }
    }

    return [for (final extract in extracts) _read(extract)];
  }

  KnowledgePassage _read(_Extract extract) {
    final index = indexes[extract.file];
    final (source, title) = index.titleOf(extract.page);
    final (headings, start) = index.headingsOf(extract.first);
    final (_, end) = index.rangeOf(extract.end - 1);
    return KnowledgePassage(
      document: index.documentOf(extract.first).name,
      source: source,
      section: [if (title.isNotEmpty) title, ...headings].join(' › '),
      text: utf8.decode(index.text(start, end), allowMalformed: true).trim(),
      file: files[extract.file],
      page: extract.page,
    );
  }
}

/// Passages of a page that follow each other.
class _Extract {
  final int file;
  final int page;
  int first;
  int end;
  int bytes;

  _Extract(this.file, this.page, this.first, this.bytes) : end = first + 1;

  bool has(int passage) => passage >= first && passage < end;
}

class _Term {
  final QuestionWord word;

  /// Where the word is, or another way to write it, in each file.
  final List<WordPlaces> places;

  /// Rare words say more.
  final double weight;

  const _Term(this.word, this.places, this.weight);

  /// What the word adds to the score of a passage.
  double get score => word.isSubject ? weight : 0.3 * weight;
}
