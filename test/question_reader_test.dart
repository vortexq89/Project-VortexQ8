import 'package:flutter_test/flutter_test.dart';
import 'package:project_vortexq8/services/question_reader.dart';

/// Reads like the engine: a token for each word. It keeps what it has read, and
/// starts over when a text has nothing new.
class _FakeEngine {
  final bool canForget;
  List<String> known = [];

  /// How many tokens each text took to read.
  final reads = <int>[];

  _FakeEngine({this.canForget = true});

  int get total => reads.fold(0, (sum, count) => sum + count);

  Future<void> read(String text) async {
    final tokens = text.split(' ');
    var shared = 0;
    while (shared < tokens.length &&
        shared < known.length &&
        tokens[shared] == known[shared]) {
      shared++;
    }
    if (shared == tokens.length || shared < known.length && !canForget) {
      shared = 0;
    }
    reads.add(tokens.length - shared);
    known = tokens;
  }
}

String _words(int from, int to) =>
    [for (var i = from; i < to; i++) 'word$i'].join(' ');

void main() {
  late _FakeEngine engine;
  late QuestionReader reader;
  final progress = <double>[];

  void start({bool canForget = true}) {
    engine = _FakeEngine(canForget: canForget);
    reader = QuestionReader(engine.read, canForget: canForget);
  }

  setUp(() {
    progress.clear();
    start();
  });

  /// Reads and answers [question] the way the app does.
  Future<int> ask(String question, {bool Function()? isStopped}) async {
    engine.reads.clear();
    await reader.read(
      question,
      isStopped: isStopped ?? () => false,
      onProgress: progress.add,
    );
    if (isStopped?.call() ?? false) return engine.total;
    await engine.read(question);
    return engine.total;
  }

  test('reads a long question in parts, and nothing twice', () async {
    expect(await ask(_words(0, 5000)), 5000);
    expect(engine.reads.length, greaterThan(3));
    expect(progress, orderedEquals(progress.toList()..sort()));
    expect(progress.first, greaterThan(0));
    expect(progress.last, lessThan(1));
  });

  test('reads a short question in one go', () async {
    expect(await ask('How are you?'), 3);
    expect(engine.reads, [3]);
    expect(progress, isEmpty);
  });

  test('reads only what is new in a chat', () async {
    final first = _words(0, 1000);
    await ask(first);
    expect(await ask('$first Hello! ${_words(1000, 2000)}'), 1001);
    // Most of a chat stays when its end is another one.
    expect(await ask('$first Bye! ${_words(3000, 3010)}'), 11);
  });

  test('does not read the same question again', () async {
    final question = _words(0, 1000);
    await ask(question);
    expect(await ask(question), lessThan(10));
    expect(await ask(question), lessThan(10));
    // An earlier question of the same chat
    expect(await ask(_words(0, 500)), lessThan(10));
  });

  test('can be stopped after each part', () async {
    var isStopped = false;
    engine = _FakeEngine();
    reader = QuestionReader((text) async {
      await engine.read(text);
      isStopped = engine.reads.length == 2;
    });
    final question = _words(0, 5000);
    final read = await ask(question, isStopped: () => isStopped);
    expect(engine.reads, hasLength(2));
    expect(read, lessThan(5000));

    // The next question goes on from there.
    expect(await ask(question, isStopped: () => false), 5000 - read);
  });

  test('starts over with models that cannot forget', () async {
    start(canForget: false);
    final question = _words(0, 2000);
    expect(await ask(question), 2000);
    expect(await ask('$question And now?'), 2002);
    expect(await ask('$question And now?'), 2002);
  });
}
