import 'dart:math';

/// Lets a model read a long question in parts.
///
/// The engine reads a question in one go. That can take minutes without a
/// graphics chip, and it cannot be stopped or say how far it is. But it keeps
/// what it has read, so a question can grow part by part.
class QuestionReader {
  /// Makes the engine read a text. It skips the start that it knows from the
  /// text before. Without anything new after that, it reads all of it again.
  final Future<void> Function(String text) _read;

  /// Whether the engine can forget the end of what it has read. With some kinds
  /// of models it can't, and reads everything again.
  final bool canForget;

  /// What the engine has read last.
  String _known = '';

  QuestionReader(this._read, {this.canForget = true});

  /// The length of the first part. The time it takes decides about the others.
  static const _firstPart = 600;
  static const _timeForPart = Duration(seconds: 3);

  /// Reads [question], except for its end. The engine reads that when it
  /// answers, which has to follow.
  ///
  /// [onProgress] gets a number from 0 to 1 after each part.
  Future<void> read(
    String question, {
    required bool Function() isStopped,
    required void Function(double progress) onProgress,
  }) async {
    final start = canForget ? _sharedLength(_known, question) : 0;
    if (start == question.length && start > _firstPart) {
      // The same question again. With another end, the last words become new.
      await _next('${question.substring(0, _wordEnd(question, start))} ?');
    }

    var end = start;
    var size = _firstPart;
    while (question.length - end > size && !isStopped()) {
      final time = Stopwatch()..start();
      end = _wordEnd(question, end + size);
      await _next(question.substring(0, end));
      onProgress((end - start) / (question.length - start));
      size =
          (size *
                  _timeForPart.inMilliseconds /
                  max(1, time.elapsedMilliseconds))
              .round()
              .clamp(_firstPart ~/ 2, size * 8);
    }
    if (!isStopped()) _known = question;
  }

  Future<void> _next(String text) async {
    _known = '';
    await _read(text);
    _known = text;
  }

  static int _sharedLength(String a, String b) {
    final length = min(a.length, b.length);
    var i = 0;
    while (i < length && a.codeUnitAt(i) == b.codeUnitAt(i)) {
      i++;
    }
    return i;
  }

  /// The end of the last word before [limit]. A part that ends within a word
  /// would teach the engine half a word, which it has to forget again.
  static int _wordEnd(String text, int limit) {
    const farthest = 200;
    final from = max(0, limit - farthest);
    final end = text.substring(from, limit).lastIndexOf(RegExp(r'\S(?=\s)'));
    return end < 0 ? limit : from + end + 1;
  }
}
