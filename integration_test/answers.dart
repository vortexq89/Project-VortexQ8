import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:integration_test/integration_test.dart';
import 'package:project_vortexq8/bindings/app_bindings.dart';
import 'package:project_vortexq8/controllers/chat_controller.dart';
import 'package:project_vortexq8/main.dart' show registerAdapters;
import 'package:project_vortexq8/models/chat_model.dart';
import 'package:project_vortexq8/services/app_directories.dart';
import 'package:project_vortexq8/services/chat_storage_service.dart';
import 'package:project_vortexq8/services/knowledge_service.dart';
import 'package:project_vortexq8/services/llm_service.dart';
import 'package:project_vortexq8/services/log_service.dart';
import 'package:project_vortexq8/services/skill_service.dart';

/// Asks a model a list of questions the way the app does it, with the library
/// and the skills, and writes the answers to a file. This is how models and
/// instructions are compared. It is no test, so it only runs by its name:
///
///     ANSWERS=job.json flutter test integration_test/answers.dart -d windows
///
/// The file `job.json` says what to do. Only the first two are needed, because
/// there is a list of questions below:
///
///     {
///       "model": "path of a GGUF file",
///       "out": "path of the Markdown file to write",
///       "questions": ["A question", ["A question", "One that follows it"]],
///       "thinking": "auto, on or off",
///       "compute": "auto, cpu, vulkan or metal",
///       "context": 0,
///       "knowledge": true,
///       "skills": true,
///       "instructions": "What the model is told before each chat"
///     }
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('answers', (tester) async {
    final path = Platform.environment['ANSWERS'];
    if (path == null) fail('ANSWERS has to name a file that says what to do.');
    final job = jsonDecode(await File(path).readAsString()) as Map;
    await tester.pumpWidget(const SizedBox());
    final data = await Directory.systemTemp.createTemp('vortexq8_answers_');
    testDataDirectory = data;
    Hive.init(data.path);
    registerAdapters();
    await Hive.openBox<ChatModel>('chats');
    await Hive.openBox('settings');
    AppBindings().dependencies();
    Get.find<LogService>().init();
    final storage = await Get.find<ChatStorageService>().init();
    storage
      ..contextLength = job['context'] as int? ?? 0
      ..thinking = job['thinking'] as String? ?? 'auto'
      ..backendType = job['compute'] as String? ?? 'auto'
      ..useKnowledge = job['knowledge'] as bool? ?? true
      ..useSkills = job['skills'] as bool? ?? true;
    await Get.find<KnowledgeService>().init();
    await Get.find<SkillService>().init();

    final out = File(job['out'] as String)..writeAsStringSync('');
    void write(String text) =>
        out.writeAsStringSync('$text\n', mode: FileMode.append, flush: true);
    final llm = Get.find<LlmService>();
    final time = Stopwatch()..start();
    await llm.loadModel(job['model'] as String);
    final graphics = llm.graphicsName.value;
    write(
      '# ${llm.loadedModelFilename}\n\n'
      'Loaded in ${time.elapsed.inSeconds} s on '
      '${graphics.isEmpty ? 'the processor' : graphics}, '
      'context ${llm.contextTokens.value}, '
      '${llm.canThink.value ? 'can think' : 'can not think'}, '
      '${Get.find<KnowledgeService>().pages} pages',
    );

    final chats = Get.find<ChatController>();
    if (job['instructions'] case final String instructions) {
      chats.setSystemPrompt(instructions);
    }
    for (final entry in job['questions'] as List? ?? _questions) {
      chats.newChat();
      for (final question in entry is List ? entry : [entry]) {
        time.reset();
        await chats.sendMessage(question as String);
        final messages = chats.activeChat!.messages;
        final help = messages[messages.length - 2].attachments;
        final answer = messages.last;
        write(
          '\n## $question\n\n'
          '- Help: ${[for (final file in help) file.name].join('; ')}\n'
          '- Read ${llm.lastPromptTokens} tokens at '
          '${llm.readingSpeed.round()} a second, wrote '
          '${llm.lastGenerationTokens.value} at '
          '${llm.writingSpeed.toStringAsFixed(1)} a second\n'
          '- Took ${time.elapsed.inSeconds} s, with '
          '${answer.secondsOfThought} s of thought\n',
        );
        if (answer.thoughts.isNotEmpty) {
          write('<details>\n\n${answer.thoughts.trim()}\n\n</details>\n');
        }
        write(answer.error ?? answer.content);
        if (answer.isCut) write('\n(There was no room for the rest.)');
      }
    }
    write('\nThe end.');
    await llm.unloadModel();
    await Hive.close();
    try {
      await data.delete(recursive: true);
    } on FileSystemException {
      // Windows may keep a file open for a moment longer.
    }
  }, timeout: const Timeout(Duration(hours: 6)));
}

/// A little of everything that people ask.
const _questions = [
  'What is the difference between a mutex and a semaphore?',
  'How do I read a value from another process in C# with ReadProcessMemory? '
      'Show working code.',
  'What is the capital of Australia, and why is it not Sydney?',
  'A shirt costs 40 after a discount of 20 percent, what was the price before?',
  ['Explain what a B-tree index is', 'When is it slower than no index?'],
  'Write a short email to my landlord about a broken heater.',
  'Why did the Roman Empire in the west fall?',
  'Which planet has the most moons?',
  'Give me an nmap command that finds all web servers in my network '
      '192.168.1.0/24 and shows their versions',
  'How do I make a World of Warcraft addon that shows my health in a small '
      'frame?',
  'What is better for a small web shop, PostgreSQL or MongoDB?',
  "Explain quantum entanglement like I'm 10",
  'Fix this: for i in range(10) print(i)',
  "Translate 'The meeting was postponed until further notice' into German and "
      'French',
  'Tell me a joke about programmers',
  ['Who won the FIFA World Cup in 2018?', 'And what was the score?'],
  r'What does the Windows registry key '
      r'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run do?',
  'Plan a 3 day trip to Rome',
  'My Python program gets slower the longer it runs. How do I find out why?',
  'Write a PowerShell script that saves the ten largest files on drive C as a '
      'CSV file',
];
