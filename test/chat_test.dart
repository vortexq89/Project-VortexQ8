import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:project_vortexq8/controllers/chat_controller.dart';
import 'package:project_vortexq8/main.dart' show registerAdapters;
import 'package:project_vortexq8/models/chat_model.dart';
import 'package:project_vortexq8/services/chat_storage_service.dart';
import 'package:project_vortexq8/services/knowledge_service.dart';
import 'package:project_vortexq8/services/llm_service.dart';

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

  @override
  Future<int> getContextSize() async => contextSize;

  @override
  Future<int> countTokens(String text) async => text.split(' ').length;

  @override
  Future<void> stopGeneration() async => pause?.complete();

  @override
  Stream<String> generate({
    required List<Map<String, String>> messages,
    String? systemPrompt,
    double temperature = 0.7,
  }) async* {
    sent = messages;
    instructions = systemPrompt;
    heat = temperature;
    if (failure case final failure?) throw failure;
    yield answers.first;
    if (pause case final pause?) {
      await pause.future;
      return;
    }
    yield* Stream.fromIterable(answers.skip(1));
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
    expect(llm.instructions, 'Be brief.');

    chats.setInstructions(chats.activeChat!, 'Be funny.');
    await chats.sendMessage('Two');
    expect(llm.instructions, 'Be funny.');

    // Opening a chat does not change what new chats start with.
    chats.openChat(chats.chats.single.id);
    chats.newChat();
    await chats.sendMessage('Three');
    expect(llm.instructions, 'Be brief.');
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
    while (chats.activeChat!.messages.length < 2 ||
        chats.activeChat!.messages.last.content.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    chats.stopGeneration();
    expect(chats.isGenerating, isFalse);
    await sending;
    expect(chats.activeChat!.messages.last.content, 'Hello');
    expect(chats.activeChat!.messages.last.error, isNull);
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
