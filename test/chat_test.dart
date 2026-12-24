import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:project_vortexq8/controllers/chat_controller.dart';
import 'package:project_vortexq8/main.dart' show registerAdapters;
import 'package:project_vortexq8/models/attachment_model.dart';
import 'package:project_vortexq8/models/chat_model.dart';
import 'package:project_vortexq8/services/chat_storage_service.dart';
import 'package:project_vortexq8/services/knowledge_service.dart';
import 'package:project_vortexq8/services/llm_service.dart';
import 'package:project_vortexq8/services/skill_service.dart';

/// A model that answers with [answers], and counts a token for each word.
class _FakeLlm extends LlmService {
  List<String> answers = ['Hello', ' there.'];
  Object? failure;
  int contextSize = 4096;

  /// Holds back the rest of an answer after its first part.
  Completer<void>? pause;

  List<Map<String, String>> sent = [];
  String? instructions;
  double? heat;
  int? room;

  /// What it thinks before an answer, when it may.
  List<String> thoughts = [];

  @override
  Future<int> getContextSize() async => contextSize;

  @override
  Future<int> countTokens(String text) async => text.split(' ').length;

  int stops = 0;

  @override
  bool wasStopped = false;

  /// A real model finishes what it is doing.
  bool needsTimeToStop = false;

  @override
  Future<void> stopGeneration() async {
    stops++;
    if (!needsTimeToStop) pause?.complete();
  }

  @override
  Stream<String> generate({
    required List<Map<String, String>> messages,
    String? systemPrompt,
    double temperature = 0.7,
    int roomToThink = 0,
    void Function(String text)? onThought,
  }) async* {
    sent = messages;
    instructions = systemPrompt;
    heat = temperature;
    room = roomToThink;
    if (failure case final failure?) throw failure;
    if (roomToThink > 0) thoughts.forEach(onThought!);
    yield answers.first;
    if (pause case final pause?) {
      await pause.future;
      return;
    }
    yield* Stream.fromIterable(answers.skip(1));
  }
}

Future<void> _until(bool Function() isTrue) async {
  while (!isTrue()) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _FakeLlm llm;
  late ChatController chats;

  /// Starts the controller, as the app does.
  Future<void> open() async {
    await Hive.openBox<ChatModel>('chats');
    await Hive.openBox('settings');
    Get.put(await ChatStorageService().init());
    llm = _FakeLlm();
    Get.put<LlmService>(llm);
    Get.put(
      await KnowledgeService().init(directory: Directory('${dir.path}/k')),
    );
    Get.put(SkillService());
    chats = Get.put(ChatController());
  }

  Future<void> close() async {
    Get.reset();
    await Hive.close();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('chat-test-');
    Hive.init(dir.path);
    if (!Hive.isAdapterRegistered(0)) registerAdapters();
    await open();
  });

  tearDown(() async {
    await close();
    await dir.delete(recursive: true);
  });

  test('an empty chat is only saved with its first message', () async {
    chats.newChat();
    expect(chats.chats, isEmpty);

    await chats.sendMessage('  Say hello  ');
    expect(chats.activeChat!.title, 'Say hello');
    expect(
      [for (final message in chats.activeChat!.messages) message.content],
      ['Say hello', 'Hello there.'],
    );
    expect(chats.isGenerating, isFalse);

    await close();
    await open();
    expect(chats.chats.single.messages.last.content, 'Hello there.');
  });

  test('uses the temperature and the instructions of the chat', () async {
    chats.setTemperature(1.3);
    chats.setSystemPrompt('Be brief.');
    await chats.sendMessage('One');
    expect(llm.heat, 1.3);
    // The model would not know the date otherwise.
    expect(
      llm.instructions,
      matches(RegExp(r'^Be brief\.\n\nToday is \w+, \w+ \d+, \d{4}\.$')),
    );

    chats.setInstructions(chats.activeChat!, 'Be funny.');
    await chats.sendMessage('Two');
    expect(llm.instructions, startsWith('Be funny.'));

    // Opening a chat does not change what new chats start with.
    chats.openChat(chats.chats.single.id);
    chats.newChat();
    await chats.sendMessage('Three');
    expect(llm.instructions, startsWith('Be brief.'));

    // No instructions really are none.
    chats.setSystemPrompt('');
    chats.newChat();
    await chats.sendMessage('Four');
    expect(llm.instructions, isEmpty);
  });

  test('writes the last answer again', () async {
    await chats.sendMessage('Question');
    llm.answers = ['Another', ' answer.'];
    await chats.regenerate();
    expect(
      [for (final message in chats.activeChat!.messages) message.content],
      ['Question', 'Another answer.'],
    );
    expect(llm.sent.map((message) => message['content']), ['Question']);
  });

  test('keeps what was written when it is stopped', () async {
    llm.pause = Completer();
    final sending = chats.sendMessage('Question');
    await _until(() => chats.activeChat!.messages.last.content == 'Hello');
    chats.stopGeneration();
    expect(chats.isGenerating, isFalse);
    await sending;
    expect(chats.activeChat!.messages.last.content, 'Hello');
    expect(chats.activeChat!.messages.last.error, isNull);
  });

  test('ends a stopped answer at once, while the model still reads', () async {
    llm
      ..answers = ['']
      ..pause = Completer()
      ..needsTimeToStop = true;
    final sending = chats.sendMessage('Question');
    await _until(() => llm.sent.isNotEmpty);
    chats.stopGeneration();
    await sending;
    expect(chats.isGenerating, isFalse);
    final reply = chats.activeChat!.messages.last;
    expect(reply.error, 'Stopped before the answer started.');

    // The next question waits until the model is ready again.
    final first = llm.pause!;
    llm
      ..answers = ['Hello', ' again.']
      ..pause = null;
    final next = chats.sendMessage('Another question');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(chats.isWaiting.value, isTrue);
    expect(chats.activeChat!.messages.last.content, isEmpty);
    first.complete();
    await next;
    expect(chats.isWaiting.value, isFalse);
    expect(chats.activeChat!.messages.last.content, 'Hello again.');
    expect(reply.content, isEmpty);
  });

  test('tells an empty answer from one that another model ended', () async {
    llm.answers = [''];
    await chats.sendMessage('Hi');
    final reply = chats.activeChat!.messages.last;
    expect(reply.error, 'The model ended without an answer.');

    llm.wasStopped = true;
    await chats.sendMessage('Hi');
    expect(
      chats.activeChat!.messages.last.error,
      'Stopped before the answer started.',
    );
  });

  test('waits for the API, and does not stop its answer', () async {
    final other = Completer<void>();
    unawaited(llm.inLine(() => other.future));
    final sending = chats.sendMessage('Question');
    expect(chats.isWaiting.value, isTrue);
    chats.stopGeneration();
    await sending;
    expect(llm.stops, 0);
    expect(
      chats.activeChat!.messages.last.error,
      'Stopped before the answer started.',
    );

    final next = chats.regenerate();
    other.complete();
    await next;
    expect(chats.activeChat!.messages.last.content, 'Hello there.');
    expect(chats.activeChat!.messages, hasLength(2));
  });

  test('shows a failure with the message and leaves it out later', () async {
    llm.failure = Exception('The engine stopped.');
    await chats.sendMessage('First');
    final failed = chats.activeChat!.messages.last;
    expect(failed.error, 'The engine stopped.');
    expect(failed.content, isEmpty);

    llm.failure = null;
    await chats.sendMessage('Second');
    expect(
      [for (final message in llm.sent) message['content']],
      ['First', 'Second'],
    );
  });

  test(
    'a long chat drops its oldest messages and starts with a question',
    () async {
      llm.contextSize = 400;
      llm.answers = [List.filled(60, 'word').join(' ')];
      for (var i = 0; i < 6; i++) {
        await chats.sendMessage('Question number $i');
      }
      expect(llm.sent.length, lessThan(11));
      expect(llm.sent.first['role'], 'user');
      expect(llm.sent.last['content'], 'Question number 5');
      // Nothing is removed from the chat itself.
      expect(chats.activeChat!.messages, hasLength(12));
    },
  );

  test('continues a long answer from its end', () async {
    llm.contextSize = 2000;
    llm.answers = [
      [for (var i = 0; i < 1900; i++) 'word$i'].join(' '),
    ];
    await chats.sendMessage('Write a long text');
    llm.lastAnswerWasCut.value = true;
    await chats.regenerate();
    expect(chats.activeChat!.messages.last.isCut, isTrue);

    await chats.continueAnswer();
    expect(
      [for (final message in llm.sent) message['role']],
      ['user', 'assistant', 'user'],
    );
    expect(llm.sent.first['content'], 'Write a long text');
    expect(llm.sent[1]['content'], endsWith('word1899'));
    final words = [
      for (final message in llm.sent) ...message['content']!.split(' '),
    ];
    expect(words.length, inInclusiveRange(900, 1500));
  });

  test('a question about an attached file leaves the library out', () async {
    final notes = File('${dir.path}/notes.txt');
    await notes.writeAsString('# Titles\n\nA title for a text of few words.');
    await Get.find<KnowledgeService>().add(notes.path);
    List<String> used() => [
      for (final message in chats.activeChat!.messages)
        for (final attachment in message.attachments)
          if (attachment.isPassage) attachment.name,
    ];
    const question = 'Give this text a title of three words.';
    await chats.sendMessage(question);
    expect(used(), ['notes.txt › Titles']);

    chats.newChat();
    chats.pendingAttachments.add(
      AttachmentModel(name: 'story.txt', text: 'Once upon a time'),
    );
    await chats.sendMessage(question);
    expect(used(), isEmpty);
    // The file still belongs to the chat with the next question.
    await chats.sendMessage('Now a longer title for this text');
    expect(used(), isEmpty);
  });

  test('keeps what a model thinks apart from its answer', () async {
    llm
      ..thoughts = ['Hmm, ', 'I see.']
      ..writingSpeed = 100
      ..contextTokens.value = 9000;
    const question = 'Why is the sky blue?';
    await chats.sendMessage(question);
    expect(llm.room, 0, reason: 'this model cannot think');

    llm.canThink.value = true;
    await chats.sendMessage(question);
    expect(llm.room, 2500);
    final reply = chats.activeChat!.messages.last;
    expect(reply.thoughts, 'Hmm, I see.');
    expect(reply.content, 'Hello there.');
    // The model does not read its old thoughts again.
    await chats.sendMessage('And at night?');
    expect('${llm.sent}', isNot(contains('I see.')));

    // Nobody waits for thoughts about a greeting, or on a slow device.
    chats.newChat();
    await chats.sendMessage('Hi');
    expect(llm.room, 0);
    llm.writingSpeed = 8;
    await chats.sendMessage(question);
    expect(llm.room, 0);

    chats.setThinking('on');
    await chats.sendMessage(question);
    expect(llm.room, 3000);
    chats.setThinking('off');
    llm.writingSpeed = 100;
    await chats.sendMessage(question);
    expect(llm.room, 0);

    await close();
    await open();
    expect(chats.thinking.value, 'off');
    expect(
      chats.chats.last.messages[3].thoughts,
      'Hmm, I see.',
      reason: 'the chat keeps them',
    );
  });

  test('a question gets the advice that fits it', () async {
    final skills = Get.find<SkillService>()
      ..use([
        Skill(
          name: 'Poems',
          words: 'poem',
          advice: 'Use pictures.',
          needsFacts: false,
        ),
        Skill(name: 'Python', words: 'python', advice: 'Name the types.'),
      ]);
    final notes = File('${dir.path}/snakes.txt');
    await notes.writeAsString('# Python\n\nThe python is a snake.');
    await Get.find<KnowledgeService>().add(notes.path);
    List<String> used() => [
      for (final file
          in chats.activeChat!.messages.reversed.elementAt(1).attachments)
        file.name,
    ];

    await chats.sendMessage('What is a python?');
    expect(used(), ['Python', 'snakes.txt › Python']);
    final sent = llm.sent.last['content']!;
    expect(sent, contains('Name the types.'));
    expect(sent, endsWith('What is a python?'));

    // A made-up text needs no facts.
    await chats.sendMessage('Write a poem about a python');
    expect(used(), ['Poems']);
    // The help for an earlier question takes no room any more.
    expect(llm.sent.first['content'], 'What is a python?');

    // This is still about the poem.
    await chats.sendMessage('Make it shorter');
    expect(used(), ['Poems']);
    skills.setOn(skills.named('Poems')!, false);
    await chats.regenerate();
    expect(used(), isNot(contains('Poems')));

    // The user knows best.
    chats.newChat();
    chats.useSkill(skills.named('Python')!);
    await chats.sendMessage('Good morning');
    expect(used(), ['Python']);
  });

  test('a model learns which day it is', () {
    final day = DateTime(2027, 3, 7);
    expect(
      LlmService.instructionsFor('Be kind.', now: day),
      'Be kind.\n\nToday is Sunday, March 7, 2027.',
    );
    // Someone who wants no instructions gets none.
    expect(LlmService.instructionsFor(' ', now: day), isEmpty);
  });

  test('a model thinks first when it is fast enough', () {
    final llm = LlmService()
      ..contextTokens.value = 9000
      ..writingSpeed = 40;
    expect(llm.roomToThink('auto'), 0, reason: 'it can not think');
    llm.canThink.value = true;
    expect(llm.roomToThink('auto'), 1000);
    expect(llm.roomToThink('on'), 3000);
    expect(llm.roomToThink('off'), 0);
    llm.writingSpeed = 400;
    expect(llm.roomToThink('auto'), 3000, reason: 'the answer needs room');
    llm.writingSpeed = 9;
    expect(llm.roomToThink('auto'), 0);
    expect(llm.roomToThink('on'), 3000);
  });

  test('looks up as much as the model reads in a short time', () {
    expect(ChatController.bytesToLookUp(8192, 0), 3000);
    expect(ChatController.bytesToLookUp(8192, 5), 1600);
    expect(ChatController.bytesToLookUp(8192, 100), 4000);
    expect(ChatController.bytesToLookUp(16384, 2000), 9000);
    // Never more than a quarter of the context
    expect(ChatController.bytesToLookUp(2048, 2000), 2048);
  });

  test('chats that start one right after the other stay apart', () async {
    for (var i = 0; i < 9; i++) {
      await chats.sendMessage('Question $i');
      chats.newChat();
    }
    expect({for (final chat in chats.chats) chat.id}, hasLength(9));
  });

  test('deleted chats do not come back', () async {
    await chats.sendMessage('One');
    chats.newChat();
    await chats.sendMessage('Two');
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await chats.deleteChat(chats.activeChatId.value!);
    expect(chats.chats.single.title, 'One');
    expect(chats.activeChat, isNull);

    await chats.deleteAllChats();
    await close();
    await open();
    expect(chats.chats, isEmpty);
  });

  group('thoughts of a model', () {
    Future<String> visible(List<String> tokens) =>
        LlmService.withoutThoughts(Stream.fromIterable(tokens)).join();

    test('are left out', () async {
      expect(
        await visible(['<think>', 'Hmm.', '</think>', '\n\nYes.']),
        'Yes.',
      );
      expect(
        await visible(['<|chan', 'nel>thought\nHmm.<chan', 'nel|>Yes.']),
        'Yes.',
      );
      expect(await visible(['<think>a</think> <think>b</think>']), '');
      expect(await visible(['<think>never ends']), '');
    });

    test('do not take normal text with them', () async {
      const text = 'If a < b then <thing> and </thing>.';
      expect(await visible(text.split('')), text);
      expect(await visible(['Hello', ' world']), 'Hello world');
      expect(await visible(['a <']), 'a <');
    });
  });
}
