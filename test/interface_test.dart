import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:project_vortexq8/bindings/app_bindings.dart';
import 'package:project_vortexq8/controllers/chat_controller.dart';
import 'package:project_vortexq8/controllers/navigation.dart';
import 'package:project_vortexq8/controllers/theme_controller.dart';
import 'package:project_vortexq8/main.dart' show registerAdapters;
import 'package:project_vortexq8/models/attachment_model.dart';
import 'package:project_vortexq8/models/chat_model.dart';
import 'package:project_vortexq8/models/message_model.dart';
import 'package:project_vortexq8/screens/shell.dart';
import 'package:project_vortexq8/screens/start_screen.dart';
import 'package:project_vortexq8/services/app_directories.dart';
import 'package:project_vortexq8/services/chat_storage_service.dart';
import 'package:project_vortexq8/services/knowledge_service.dart';
import 'package:project_vortexq8/services/llm_service.dart';
import 'package:project_vortexq8/services/local_api_server_service.dart';
import 'package:project_vortexq8/services/model_manager.dart';
import 'package:project_vortexq8/theme/app_theme.dart';
import 'package:project_vortexq8/widgets/code_block.dart';
import 'package:project_vortexq8/widgets/common.dart';

const _answer = '''
## A heading

Some **bold** text, `code`, a [link](https://example.com) and a list:

1. One
2. Two

```python
for i in range(10):
    print("a rather long line of code that does not fit on the screen of a phone", i)
```

| Name | Value | Another rather long column title | And one more |
| --- | --- | --- | --- |
| a | 1 | something | something else |

> A quote

![a picture](https://example.com/picture.png)
''';

/// The app has to fit on each of these. An overflow fails the test.
const _sizes = {
  'a small phone': Size(320, 568),
  'a phone': Size(390, 844),
  'a tablet': Size(900, 1200),
  'a computer': Size(1440, 900),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUpAll(() async {
    // The test font is much wider than the real ones.
    const fonts = {
      AppFonts.display: ['BricolageGrotesque-600', 'BricolageGrotesque-800'],
      AppFonts.body: ['InstrumentSans-400', 'InstrumentSans-600'],
      AppFonts.code: ['JetBrainsMono-400'],
    };
    for (final MapEntry(key: family, value: files) in fonts.entries) {
      final loader = FontLoader(family);
      for (final file in files) {
        loader.addFont(rootBundle.load('assets/fonts/$file.ttf'));
      }
      await loader.load();
    }
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('interface-test-');
    testDataDirectory = dir;
    Hive.init(dir.path);
    if (!Hive.isAdapterRegistered(0)) registerAdapters();
    // Kept in memory, because a file is never written in a widget test.
    await Hive.openBox<ChatModel>('chats', bytes: Uint8List(0));
    await Hive.openBox('settings', bytes: Uint8List(0));
    await Hive.openBox('models_meta', bytes: Uint8List(0));
    Get.put(ThemeController());
    AppBindings().dependencies();
    await Get.find<ChatStorageService>().init();
    await Get.find<ModelManager>().init();
    await Get.find<LlmService>().init();
    await Get.find<KnowledgeService>().init();
    await Get.find<LocalApiServerService>().init();
    currentPage.value = AppPage.chat;
  });

  tearDown(() async {
    Get.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> show(
    WidgetTester tester,
    Size size, {
    ThemeMode mode = ThemeMode.dark,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        scaffoldMessengerKey: messengerKey,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        home: const Shell(),
      ),
    );
    await tester.pump();
  }

  ChatModel exampleChat() => ChatModel(
    id: '1',
    title: 'A chat with a title that is too long for the list of chats',
    messages: [
      MessageModel(
        role: MessageRole.user,
        content: 'A question',
        attachments: [
          AttachmentModel(name: 'a file with a long name.txt', text: 'text'),
          AttachmentModel(name: 'linux.md › Files', text: 'x', isPassage: true),
        ],
      ),
      MessageModel(
        role: MessageRole.assistant,
        content: _answer,
        tokensPerSecond: 12.3,
      ),
    ],
  );

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('all pages fit on $name', (tester) async {
      await show(tester, size);
      expect(find.text('Ask anything.\nIt stays on this device.'), findsOne);

      for (final page in AppPage.values.skip(1)) {
        await tester.tap(find.text(page.title).last);
        await tester.pump();
        expect(currentPage.value, page);
        // Builds the whole list, so that every part of the page is checked.
        final list = find.descendant(
          of: find.byType(PageFrame),
          matching: find.byType(Scrollable),
        );
        for (var i = 0; i < 12; i++) {
          await tester.drag(list.first, const Offset(0, -500));
          await tester.pump();
        }
      }
    });

    testWidgets('a chat fits on $name in the light theme', (tester) async {
      final chats = Get.find<ChatController>();
      chats.chats.add(exampleChat());
      chats.openChat('1');
      await show(tester, size, mode: ThemeMode.light);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Answer again'), findsOne);
      expect(find.text('12.3 tokens a second'), findsOne);
      await tester.drag(find.byType(ListView).last, const Offset(0, 900));
      await tester.pumpAndSettle();
      expect(find.text('Found in your knowledge library'), findsOne);
      expect(find.byType(CodeBlock), findsOne);

      if (size.width < wideLayout) {
        await tester.tap(find.byTooltip('Chats'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField).last, 'zebra');
      await tester.enterText(
        find.widgetWithText(TextField, 'Search chats'),
        'range(10)',
      );
      await tester.pump();
      expect(find.byTooltip('Chat options'), findsOne);
      await tester.enterText(
        find.widgetWithText(TextField, 'range(10)'),
        'nowhere',
      );
      await tester.pump();
      expect(find.text('No chat contains “nowhere”.'), findsOne);
    });
  }

  testWidgets('the first start offers a model', (tester) async {
    await show(tester, _sizes['a computer']!);
    expect(find.text('Download'), findsWidgets);
    await tester.enterText(find.byType(TextField).last, 'Hello');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 50));
    // There is nothing to answer with, so it leads to the models.
    expect(currentPage.value, AppPage.models);
    expect(Get.find<ChatController>().chats, isEmpty);
  });

  testWidgets('one can type right away on a computer', (tester) async {
    await show(tester, _sizes['a computer']!);
    await tester.pump();
    final field = find.widgetWithText(TextField, 'Write a message');
    final focus = tester.widget<TextField>(field).focusNode!;
    expect(focus.hasFocus, isTrue);

    currentPage.value = AppPage.models;
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isFalse);

    currentPage.value = AppPage.chat;
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
  });

  testWidgets('a chat can be renamed and deleted', (tester) async {
    final chats = Get.find<ChatController>();
    chats.chats.add(exampleChat());
    await show(tester, _sizes['a computer']!);

    await tester.tap(find.byTooltip('Chat options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'My chat');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('My chat'), findsOne);

    await tester.tap(find.byTooltip('Chat options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(chats.chats, isEmpty);
    expect(find.text('Your chats will be listed here.'), findsOne);
  });

  testWidgets('a message that stopped a model from loading is shown', (
    tester,
  ) async {
    await Get.find<ChatStorageService>().setModelBeingLoaded('big.gguf');
    await show(tester, _sizes['a phone']!);
    await tester.pumpAndSettle();
    expect(find.text('The model did not load'), findsOne);
  });

  testWidgets('a second copy of the app says that one is open', (tester) async {
    tester.view.physicalSize = _sizes['a small phone']!;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var tries = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: StartProblem(
          error: const FileSystemException('lock failed', '/data/chats.lock'),
          onRetry: () => tries++,
        ),
      ),
    );
    expect(find.textContaining('already open'), findsOne);
    await tester.tap(find.text('Try again'));
    expect(tries, 1);
  });
}
