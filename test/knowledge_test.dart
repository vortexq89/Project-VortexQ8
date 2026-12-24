import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:project_vortexq8/models/attachment_model.dart';
import 'package:project_vortexq8/models/chat_model.dart';
import 'package:project_vortexq8/models/message_model.dart';
import 'package:project_vortexq8/screens/knowledge_page_screen.dart';
import 'package:project_vortexq8/screens/knowledge_screen.dart';
import 'package:project_vortexq8/services/attachment_reader.dart';
import 'package:project_vortexq8/services/chat_storage_service.dart';
import 'package:project_vortexq8/services/knowledge_index.dart';
import 'package:project_vortexq8/services/knowledge_search.dart';
import 'package:project_vortexq8/services/knowledge_service.dart';
import 'package:project_vortexq8/widgets/attachment_chip.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('knowledge-test-');
  });

  tearDown(() => tempDir.delete(recursive: true));

  String write(String name, String text) {
    final file = File('${tempDir.path}/$name');
    file.writeAsStringSync(text);
    return file.path;
  }

  /// Makes a file that can be searched. A document has a name, a text, and the
  /// sources of its pages when it is a subject of the app.
  KnowledgeFile index(
    Map<String, String> documents, {
    List<String> sources = const [],
    bool areNarrow = false,
  }) {
    final path = '${tempDir.path}/${documents.keys.first}.vxq';
    final writer = KnowledgeIndexWriter(path);
    for (final MapEntry(key: name, value: text) in documents.entries) {
      writer.add(utf8.encode(text), {
        'name': name,
        if (sources.isNotEmpty) ...{
          'id': name.toLowerCase(),
          'description': 'All about $name',
          'group': 'Things to know',
          'bytes': text.length,
          'sources': [
            for (final source in sources)
              {
                'name': source,
                'license': 'CC0',
                'address': 'https://a.org',
                if (areNarrow) 'isNarrow': true,
              },
          ],
        },
      });
    }
    writer.close();
    return KnowledgeFile(path);
  }

  final filler = [
    for (var i = 0; i < 40; i++)
      '# Topic $i\n\nPlain words about gardens, rivers and weather $i.',
  ].join('\n\n');

  group('searchKnowledge', () {
    test('finds the passage and names its section', () {
      final file = index({
        'guide.md':
            '''
$filler

# Services

## Persistence

Programs that start with Windows are often registered as services.

## Removal

Use the sc command to delete one.
''',
      });
      final found = searchKnowledge([
        file,
      ], 'How do programs register a Windows service?');
      expect(found.first.document, 'guide.md');
      expect(found.first.section, startsWith('Services'));
      expect(found.first.text, contains('Programs that start'));
      // The whole page, whose title is known already
      expect(
        readKnowledgePage(found.first),
        allOf(contains('Programs that start'), contains('Use the sc command')),
      );
    });

    test('ignores a wish about the length of the answer', () {
      final file = index({
        'guide': '# Tides\n\nThe moon causes tides.\n\n$filler',
      });
      final found = searchKnowledge([
        file,
      ], 'What causes the tides? Answer briefly in three short sentences.');
      expect(found.first.section, 'Tides');
    });

    test('returns nothing when the documents do not fit', () {
      final file = index({'guide': '$filler\n\nThe capital has a river.'});
      expect(searchKnowledge([file], 'hello, how are you?'), isEmpty);
      expect(
        searchKnowledge([file], 'What is the capital of France?'),
        isEmpty,
      );
      expect(searchKnowledge([file], ''), isEmpty);
      expect(searchKnowledge([], 'rivers'), isEmpty);
    });

    test('looks nothing up for something made up', () {
      final file = index({'guide': '# Dragons\n\nA dragon is a lizard.'});
      expect(searchKnowledge([file], 'What is a dragon?'), hasLength(1));
      expect(searchKnowledge([file], 'Write a poem about a dragon'), isEmpty);
    });

    test('understands a question together with the one before it', () {
      final file = index({
        'guide':
            '''
$filler

# Services

Create a Windows service with sc create.

# Deleting services

Remove a Windows service with sc delete.
''',
      });
      List<String> find(String question, List<String> earlier) => [
        for (final passage in searchKnowledge(
          [file],
          question,
          earlier: earlier,
        ))
          passage.section,
      ];
      const first = 'How do I create a Windows service?';
      expect(
        find('How do I remove it?', ['Tell me about rivers', first]),
        contains('Deleting services'),
      );
      expect(find('How do I remove it?', ['Tell me a joke']), isEmpty);
    });

    test('understands a question about the last answer', () {
      final file = index({
        'guide':
            '''
$filler

# Australia

A country with many beaches.

# Canberra

About 480,000 people live in Canberra, the capital of Australia.

# River

Many people live near one. There are fish in it.
''',
      });
      List<String> find(String question, {String answer = ''}) => [
        for (final passage in searchKnowledge(
          [file],
          question,
          earlier: ['What is the capital of Australia?'],
          answer: answer,
        ))
          passage.section,
      ];
      const answer = 'The capital of Australia is Canberra. It is no port.';
      for (final question in [
        'How many people live there?',
        'And how many people does it have?',
        'What about its people?',
      ]) {
        expect(find(question, answer: answer).first, 'Canberra');
      }
      // This one is about something else.
      expect(find('How many fish are there?', answer: answer), ['River']);
    });

    test('leaves out questions that are only about an attached file', () {
      final file = index({
        'guide':
            '''
$filler

# Titles

A good title for a text has three words and names the main point.

# Safe mode

CreateFile opens files. Safe mode starts Windows without services.
''',
      });
      List<String> find(String question, {bool hasFiles = true}) => [
        for (final passage in searchKnowledge(
          [file],
          question,
          hasFiles: hasFiles,
        ))
          passage.section,
      ];
      const title = 'Give this text a title of three words.';
      expect(find(title), isEmpty);
      expect(find(title, hasFiles: false), ['Titles']);
      expect(find('Is it safe?'), isEmpty);

      expect(find('Does it stop services in safe mode?'), ['Safe mode']);
      expect(find('What does CreateFile do?'), ['Safe mode']);
    });

    test('corrects a typing mistake and knows short forms', () {
      final file = index({
        'guide':
            '$filler\n\n# Photosynthesis\n\nPlants turn light into sugar.'
            '\n\n# Leaf\n\nMost photosynthesis happens in leaves.'
            '\n\n# Alga\n\nIt lives in water and uses photosynthesis.'
            '\n\n# Operating system\n\nIt runs the other programs.',
      });
      final found = searchKnowledge([file], 'what is photosinthesis');
      expect(found.first.section, 'Photosynthesis');
      expect(
        searchKnowledge([file], 'What is an OS?').first.section,
        'Operating system',
      );
    });

    test('finds both sides of a comparison', () {
      final file = index({
        'guide':
            '$filler\n\n# TCP\n\nIt repeats packets that were lost.'
            '\n\n# UDP\n\nIt only sends each packet once.',
      });
      final found = searchKnowledge([
        file,
      ], 'What is the difference between TCP and UDP?');
      expect(
        found.map((passage) => passage.section),
        containsAll(['TCP', 'UDP']),
      );
    });

    test('finds both things when asked which one is better', () {
      final file = index({
        'guide':
            '$filler\n\n# Go\n\nA language with a fast compiler.'
            '\n\n# Rust\n\nA language that checks who owns the memory.',
      });
      for (final question in [
        'Which is better for a beginner, Rust or Go?',
        'Should I use Rust or Go for a small server?',
      ]) {
        expect(
          searchKnowledge([file], question).map((passage) => passage.section),
          containsAll(['Go', 'Rust']),
          reason: question,
        );
      }
    });

    test('finds a page for a long question about it', () {
      final file = index({
        'guide':
            '$filler\n\n# Regular expression\n\nA pattern that describes '
            'text, such as an email address.',
      });
      final found = searchKnowledge(
        [file],
        'My son makes a website for his school club, and the forms are never '
        'filled in right. How does he write a regular expression that finds an '
        'email address?',
      );
      expect(found.first.section, 'Regular expression');
    });

    test('knows that a long name and its short form are the same', () {
      final file = index({
        'guide': '$filler\n\n# WoW addons\n\nAn addon is a folder.',
      });
      expect(
        searchKnowledge([
          file,
        ], 'How do I make a World of Warcraft addon?').first.section,
        'WoW addons',
      );
    });

    test('does not look up the people who ask', () {
      final file = index({
        'guide':
            '$filler\n\n# Grandmother\n\nThe mother of a parent.'
            '\n\n# Blood pressure\n\nThe force of the blood on the vessels.',
      });
      final found = searchKnowledge([
        file,
      ], 'What does high blood pressure do to my grandmother?');
      expect(found.map((passage) => passage.section), ['Blood pressure']);
    });

    test('prefers general pages to those for experts', () {
      final files = [
        index(
          {'Rules': '# Rules: Mutex\n\nA mutex shows which program it is.\n\n'},
          sources: ['Rules'],
          areNarrow: true,
        ),
        index(
          {
            'Computers':
                '# Wiki: Mutex\n\nA mutex guards data in a program.\n\n',
          },
          sources: ['Wiki'],
        ),
      ];
      expect(
        searchKnowledge(files, 'What is a mutex?').first.document,
        'Computers',
      );
    });

    test('searches several files, in any language', () {
      final files = [
        index({'a': filler}),
        index({
          'b': 'Обратная разработка изучает программы.\n\n– “Größe” zählt.',
        }),
      ];
      final russian = searchKnowledge(files, 'Обратная разработка?');
      expect(russian.single.document, 'b');
      expect(russian.single.text, contains('программы'));
      expect(searchKnowledge(files, 'Größe').single.document, 'b');
    });

    test('splits long text without breaking it', () {
      final line = [for (var i = 0; i < 3000; i++) 'wörd$i'].join(' ');
      final found = searchKnowledge([
        index({'long': line}),
      ], 'wörd1500').single;
      expect(utf8.encode(found.text).length, lessThan(2000));
      expect(found.text, contains('wörd1500'));
      expect(found.text, isNot(contains('\uFFFD')));
    });

    test('does not take comments in code for headings', () {
      final file = index({
        'code': '''
# Scripts

```sh
# comment
run zebra
```

```sh
# never closed
```python
# Still code
```

# Next

The quokka page.
''',
      });
      expect(searchKnowledge([file], 'zebra').single.section, 'Scripts');
      expect(searchKnowledge([file], 'quokka').single.section, 'Next');
    });

    test('uses only the subjects that are switched on', () {
      final file = index(
        {
          'Animals': '# Zoo: Jaguar\n\nA jaguar is a large cat.\n\n',
          'Cars': '# Zoo: Jaguar cars\n\nA jaguar is a fast car.\n\n',
        },
        sources: ['Zoo'],
      );
      List<String> find({Set<int> leftOut = const {}}) => [
        for (final passage in searchKnowledge([
          KnowledgeFile(file.path, leftOut: leftOut),
        ], 'What is a jaguar?'))
          passage.document,
      ];
      expect(find(), containsAll(['Animals', 'Cars']));
      expect(find(leftOut: {0}), ['Cars']);
      expect(find(leftOut: {0, 1}), isEmpty);
    });

    test('reads a library that is a part of a larger file', () {
      final alone = File(
        index({'guide': '# Quokka\n\nIt hops.'}).path,
      ).readAsBytesSync();
      final package = File('${tempDir.path}/package')
        ..writeAsBytesSync([1, 2, 3, ...alone, 4, 5]);
      final found = searchKnowledge([
        KnowledgeFile(package.path, offset: 3, length: alone.length),
      ], 'quokka');
      expect(found.single.text, contains('It hops.'));
    });
  });

  group('KnowledgeService', () {
    late KnowledgeService service;

    setUp(() async {
      Hive.init('${tempDir.path}/hive');
      await Hive.openBox('settings');
      await Hive.openBox<ChatModel>('chats');
      Get.put(await ChatStorageService().init());
      service = Get.put(KnowledgeService());
    });

    tearDown(() async {
      Get.reset();
      await Hive.close();
    });

    Future<void> init({KnowledgeFile? library}) => service.init(
      directory: Directory('${tempDir.path}/knowledge'),
      library: library,
    );

    KnowledgeFile library() => index(
      {
        'Animals':
            '# Zoo: Quokka\n\nThe quokka is a small kangaroo that hops.\n\n'
            '# Zoo: Wombat\n\nThe wombat digs.\n\n',
        'Plants': '# Zoo: Banksia\n\nThe banksia is a bush.\n\n',
      },
      sources: ['Zoo'],
    );

    test('adds, replaces, finds and removes documents', () async {
      await init();
      final path = write('notes.md', 'The quokka lives on Rottnest Island.');
      await service.add(path);
      await service.add(path);
      expect(service.documents.single.name, 'notes.md');

      final found = await service.findPassages(
        'Where does the quokka live?',
        bytes: 3000,
      );
      expect(found.single.isPassage, isTrue);
      expect(found.single.name, 'notes.md');

      service.setEnabled(false);
      expect(await service.findPassages('quokka', bytes: 3000), isEmpty);

      await service.remove(service.documents.single);
      expect(service.documents, isEmpty);
      expect(File(path).existsSync(), isTrue);
    });

    test('explains why a file can not be added', () async {
      await init();
      await expectLater(
        service.add(write('empty.txt', ' ')),
        throwsA(isA<AttachmentException>()),
      );
      expect(service.documents, isEmpty);
    });

    test('knows the subjects that come with the app', () async {
      await init(library: library());
      expect(service.pages, 3);
      final [animals, plants] = service.subjects;
      expect(
        (animals.id, animals.name, animals.group, animals.pages),
        ('animals', 'Animals', 'Things to know', 2),
      );
      expect(plants.sources.single.name, 'Zoo');

      Future<List<String>> find(String question) async => [
        for (final passage in await service.findPassages(question, bytes: 3000))
          passage.name,
      ];
      expect(await find('What is a quokka?'), ['Zoo › Quokka']);
      service.setOn(animals, false);
      expect(await find('What is a quokka?'), isEmpty);
      expect(await find('What is a banksia?'), ['Zoo › Banksia']);
      // Kept for the next start
      expect(Get.find<ChatStorageService>().subjectsOff, ['animals']);

      service.setOn(animals, true);
      final [page] = await service.browse('wombat');
      expect(await KnowledgeService.readPage(page), contains('digs'));
    });

    test('still works when its library is damaged', () async {
      await init(library: KnowledgeFile(write('bad.vxq', 'nonsense')));
      expect(service.subjects, isEmpty);
      expect(await service.findPassages('quokka', bytes: 3000), isEmpty);
    });

    testWidgets('pages can be looked for and read', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => init(library: library()));
      await tester.pumpWidget(
        const GetMaterialApp(home: Scaffold(body: KnowledgeScreen())),
      );
      expect(find.text('Things to know'), findsOneWidget);
      expect(find.text('All about Animals'), findsOneWidget);

      // Waits for a search that runs in an isolate.
      Future<void> until(Finder finder) => tester.runAsync(() async {
        while (finder.evaluate().isEmpty) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump(const Duration(milliseconds: 300));
        }
      });
      await tester.enterText(find.byType(TextField), 'wombat');
      await until(find.text('Wombat'));
      expect(find.text('Things to know'), findsNothing);

      await tester.tap(find.text('Wombat'));
      await until(find.byType(KnowledgePageScreen));
      await until(find.textContaining('digs'));
      expect(find.text('From Zoo'), findsOneWidget);
    });

    testWidgets('the library lists its documents', (tester) async {
      await tester.runAsync(() async {
        await init();
        await service.add(write('notes.md', 'text'));
      });
      await tester.pumpWidget(
        const GetMaterialApp(home: Scaffold(body: KnowledgeScreen())),
      );
      expect(find.text('notes.md'), findsOneWidget);
      expect(find.text('1 KB'), findsOneWidget);
    });
  });

  test('passages are marked as references for the model', () {
    final passage = AttachmentModel(name: 'a › b', text: 'x', isPassage: true);
    final message = MessageModel(
      role: MessageRole.user,
      content: 'Why?',
      attachments: [passage],
    );
    expect(
      message.toLlamaMessage()['content'],
      allOf(
        contains('These references'),
        endsWith(
          '--- Reference: a › b ---\nx\n--- End of reference ---\n\nWhy?',
        ),
      ),
    );
    passage.usedLength = 0;
    expect(message.toLlamaMessage()['content'], 'Why?');
  });

  testWidgets('a passage opens when it is tapped', (tester) async {
    final passage = AttachmentModel(
      name: 'guide.md › Services',
      text: 'The whole passage.',
      isPassage: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AttachmentChip(attachment: passage)),
      ),
    );
    await tester.tap(find.text('Services'));
    await tester.pumpAndSettle();
    expect(find.text('The whole passage.'), findsOneWidget);
  });
}
