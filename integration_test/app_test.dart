import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:project_vortexq8/controllers/chat_controller.dart';
import 'package:project_vortexq8/controllers/navigation.dart';
import 'package:project_vortexq8/main.dart' as app;
import 'package:project_vortexq8/models/attachment_model.dart';
import 'package:project_vortexq8/models/message_model.dart';
import 'package:project_vortexq8/services/app_directories.dart';
import 'package:project_vortexq8/services/knowledge_service.dart';
import 'package:project_vortexq8/services/llm_service.dart';
import 'package:project_vortexq8/services/local_api_server_service.dart';
import 'package:project_vortexq8/services/log_service.dart';
import 'package:project_vortexq8/widgets/common.dart';
import 'package:project_vortexq8/widgets/model_tile.dart';

/// A small model (105 MB) that answers in a few seconds without a graphics
/// chip. It is only used here, and says a lot of nonsense.
const _link =
    'https://huggingface.co/bartowski/SmolLM2-135M-Instruct-GGUF/blob/main/'
    'SmolLM2-135M-Instruct-Q4_K_M.gguf';
const _name = 'SmolLM2-135M-Instruct-Q4_K_M';

/// Uses the real app like a person does, from the first start to an answer that
/// another program gets through the API. Only the folder for the data is
/// another one.
///
/// Run it with: flutter test integration_test -d windows (or linux, macos)
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;

  testWidgets(
    'from the first start to an answer through the API',
    (tester) async {
      final data = await Directory.systemTemp.createTemp('vortexq8_test_');
      testDataDirectory = data;

      // The app sets its own handler for errors, and the test needs this one.
      final onError = FlutterError.onError;
      app.main();
      FlutterError.onError = onError;

      // A model from a link
      await _waitFor(tester, find.byTooltip('Send'));
      await _open(tester, AppPage.models);
      await _tap(tester, find.text('Add your own'));
      await _tap(tester, find.text('A download link'));
      await tester.enterText(find.byType(TextFormField).first, _link);
      await _tap(tester, find.text('Add'));
      await _waitFor(tester, find.text(_name));
      await _tap(tester, _inTile('Download'));
      // The first model loads by itself, and moves to the top of the page.
      await _waitUntil(
        tester,
        'the model is loaded',
        () => Get.find<LlmService>().isLoaded.value,
        timeout: const Duration(minutes: 15),
      );
      _position(tester).jumpTo(0);
      await _waitFor(tester, _inTile('Unload'));

      // A question
      await _open(tester, AppPage.chat);
      final answer = await _ask(tester, 'Write one sentence about the sea.');
      expect(answer.content.trim(), isNotEmpty);
      expect(answer.tokensPerSecond, greaterThan(0));

      // A question that the built-in library and a skill help with
      final knowledge = Get.find<KnowledgeService>();
      expect(knowledge.pages, greaterThan(100000), reason: 'has a library');
      await _ask(tester, 'How do I sort a list of numbers in Python?');
      expect(_help().any((help) => help.name == 'Python'), isTrue);
      expect(_help().any((help) => help.isPassage), isTrue);

      // A question about a document
      final note = File(p.join(data.path, 'office.md'));
      await note.writeAsString(
        '# The Zanzibar office\n\nThe door code of the Zanzibar office is 4711.',
      );
      await knowledge.add(note.path);
      await _ask(tester, 'What is the door code of the Zanzibar office?');
      expect(_help().first.text, contains('4711'));

      // A long answer that is stopped. This model sometimes says very little.
      final stop = find.byTooltip('Stop');
      for (var tries = 1; ; tries++) {
        await _write(
          tester,
          'Count from 1 to 500, with one number on each line.',
        );
        if (stop.hitTestable().evaluate().isNotEmpty) break;
        await _waitFor(tester, find.byTooltip('Send'));
        expect(tries, lessThan(10), reason: 'every answer was too short');
      }
      await tester.tap(stop);
      await _waitFor(tester, find.byTooltip('Send'));
      expect(Get.find<LlmService>().isGenerating.value, isFalse);

      // The graphics chip, which gives an answer without one as well
      await _open(tester, AppPage.settings);
      await _scrollTo(tester, find.text('Graphics card'));
      await _tap(tester, find.text('Graphics card'));
      await _tap(tester, find.text('Reload the model to use this'));
      await _waitUntil(
        tester,
        'the model is loaded again',
        () =>
            Get.find<LlmService>().isLoaded.value &&
            !Get.find<LlmService>().isLoadingModel.value,
      );
      await _open(tester, AppPage.chat);
      final graphicsAnswer = await _ask(
        tester,
        'Write a sentence about a cat.',
      );
      expect(graphicsAnswer.content.trim(), isNotEmpty);

      // The same model for another program
      await _open(tester, AppPage.api);
      await _tap(tester, find.byType(Switch).hitTestable().first);
      final server = Get.find<LocalApiServerService>();
      await _waitUntil(tester, 'the API runs', () => server.isRunning.value);
      final address = Uri.parse(
        'http://127.0.0.1:${server.port.value}/v1/chat/completions',
      );
      final question = jsonEncode({
        'messages': [
          {'role': 'user', 'content': 'Say hello.'},
        ],
        'max_tokens': 20,
      });
      final refused = await http.post(address, body: question);
      expect(refused.statusCode, HttpStatus.unauthorized);
      final response = await http.post(
        address,
        headers: {'Authorization': 'Bearer ${server.apiKey.value}'},
        body: question,
      );
      expect(response.statusCode, HttpStatus.ok, reason: response.body);
      final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      expect(
        ((json['choices'] as List).first as Map)['message']['content'],
        isNotEmpty,
      );

      await server.stop();
      await Get.find<LlmService>().unloadModel();
      await Hive.close();
      try {
        await data.delete(recursive: true);
      } on FileSystemException {
        // Windows may keep a file open for a moment longer.
      }
    },
    timeout: const Timeout(Duration(minutes: 25)),
  );
}

/// What the app added to the last question.
List<AttachmentModel> _help() {
  final messages = Get.find<ChatController>().activeChat!.messages;
  return messages[messages.length - 2].attachments;
}

Finder _inTile(String action) => find.descendant(
  of: find.ancestor(of: find.text(_name), matching: find.byType(ModelTile)),
  matching: find.text(action),
);

/// Opens a page with the navigation, which stands before the page on a wide
/// screen and after it on a narrow one.
Future<void> _open(WidgetTester tester, AppPage page) async {
  final titles = find.text(page.title).hitTestable();
  final wide = isWide(tester.element(titles.first));
  await _tap(tester, wide ? titles.first : titles.last);
}

/// Where the open page is scrolled to.
ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView).hitTestable().first,
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// Scrolls down to something that is not built before one can see it.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  final position = _position(tester);
  while (finder.evaluate().isEmpty &&
      position.pixels < position.maxScrollExtent) {
    position.jumpTo(min(position.pixels + 300, position.maxScrollExtent));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _waitFor(tester, finder);
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 400));
  // A message at the bottom can cover it for some seconds.
  await _waitFor(tester, finder.hitTestable());
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _write(WidgetTester tester, String question) async {
  final field = find.widgetWithText(TextField, 'Write a message');
  await _tap(tester, field);
  await tester.enterText(field, question);
  await tester.pump();
  await _tap(tester, find.byTooltip('Send'));
}

/// Asks in the open chat, and returns the finished answer.
Future<MessageModel> _ask(WidgetTester tester, String question) async {
  final chats = Get.find<ChatController>();
  final count = chats.activeChat?.messages.length ?? 0;
  await _write(tester, question);
  await _waitUntil(
    tester,
    'there is an answer to "$question"',
    () =>
        !chats.isGenerating &&
        (chats.activeChat?.messages.length ?? 0) == count + 2,
  );
  await _waitFor(tester, find.byTooltip('Answer again'));
  final answer = chats.activeChat!.messages.last;
  expect(answer.error, isNull);
  final field = tester.widget<TextField>(
    find.widgetWithText(TextField, 'Write a message'),
  );
  expect(field.focusNode!.hasFocus, isTrue, reason: 'ready for a question');
  return answer;
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(minutes: 3),
}) => _waitUntil(
  tester,
  'there is ${finder.describeMatch(Plurality.one)}',
  () => finder.evaluate().isNotEmpty,
  timeout: timeout,
);

/// Something always moves while the app works, so it never settles.
Future<void> _waitUntil(
  WidgetTester tester,
  String what,
  bool Function() isTrue, {
  Duration timeout = const Duration(minutes: 3),
}) async {
  final end = DateTime.now().add(timeout);
  while (!isTrue()) {
    if (DateTime.now().isAfter(end)) {
      final texts = tester.widgetList<Text>(find.byType(Text));
      fail(
        'Waited in vain until $what.\n'
        'On the screen: ${texts.map((text) => text.data).join(' | ')}\n'
        '${Get.find<LogService>().exportAll()}',
      );
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}
