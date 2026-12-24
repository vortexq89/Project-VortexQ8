import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:project_vortexq8/services/skill_service.dart';

/// Questions as people write them, and the skill that should answer them.
const _questions = {
  // Coding
  'write a python script that renames all my photos by date': 'Python',
  'How do I read a CSV file with pandas and plot it?': 'Data analysis',
  'python traceback: KeyError: name, how to fix': 'Debug a problem',
  'Write a debounce function in TypeScript': 'JavaScript and TypeScript',
  'make me a landing page for my bakery': 'Web pages',
  'how do i center a div in css': 'Web pages',
  'useEffect runs twice in React, why?': 'React and frontend apps',
  'Design a REST API for a library': 'Servers and web APIs',
  'segmentation fault in my C++ linked list': 'C and C++',
  'What does LINQ do in C#?': 'C# and .NET',
  'Spring Boot controller that returns JSON': 'Java and Kotlin',
  'goroutine leaks, how do I find them': 'Go',
  'the rust borrow checker says value borrowed after move': 'Rust',
  'SwiftUI list with search': 'Swift and iPhone apps',
  'Jetpack Compose screen with a ViewModel': 'Android apps',
  'RenderFlex overflowed in my flutter app': 'Flutter and Dart',
  'wordpress plugin that adds a shortcode': 'PHP and WordPress',
  'SQL query for the second highest salary': 'SQL',
  'bash script to back up a folder every night with cron': 'Shell scripts',
  'powershell: list all running services': 'PowerShell',
  'regex for a phone number': 'Regular expressions',
  'undo my last git commit': 'Git and GitHub',
  'review this code please: def f(x): return x': 'Review code',
  'what does this code do? for i in range(3): print(i)': 'Explain code',
  'my code is too slow, how can I optimize it? It runs slowly':
      'Make code faster',
  'write unit tests for this function': 'Write tests',
  'write a program that prints the first 100 primes': 'Write a program',
  'find the shortest path with dijkstra': 'Algorithms',
  'convert this code to rust': 'Convert code',
  // Data, computers and networks
  'is this difference statistically significant? p value 0.04': 'Statistics',
  'excel formula to sum values if another column says paid': 'Spreadsheets',
  'which chart should I use for sales over time': 'Charts',
  'train a classifier with scikit-learn': 'Machine learning',
  'which GGUF quantization fits into 16 GB of VRAM?': 'Local AI models',
  'improve this prompt for me': 'Prompts',
  'my windows 11 pc is slow after an update': 'Fix Windows',
  'install nginx on ubuntu': 'Linux administration',
  'write a dockerfile for a node app': 'Docker',
  'pod is in CrashLoopBackOff': 'Kubernetes',
  'how many hosts in a /26 subnet': 'Networks',
  'which laptop should I buy for 800 dollars': 'Choose hardware',
  'blink an LED with an Arduino': 'Electronics and Arduino',
  'I deleted photos from my sd card, can I recover deleted files':
      'Back up and rescue data',
  'is this email real or phishing?': 'Stay safe online',
  // Writing
  'write an email to my boss asking for a day off': 'E-mails',
  'proofread this paragraph': 'Improve a text',
  'write an essay about climate change': 'Essays and articles',
  'write a short story about a dragon': 'Stories',
  'write a haiku about rain': 'Poems and lyrics',
  'translate "good morning" into Japanese': 'Translate',
  'summarize this article': 'Summaries',
  'instagram caption for a sunset photo': 'Social media posts',
  'cover letter for a nurse job': 'CV and job applications',
  // Science and study
  'solve for x: 3x + 5 = 20': 'Mathematics',
  'what is 15 percent of 240': 'Mathematics',
  'why does time slow down in special relativity': 'Physics',
  'balance the equation C3H8 + O2': 'Chemistry',
  'how does photosynthesis work': 'Biology and medicine',
  'why did world war 1 start': 'History and politics',
  'make a study plan for my anatomy exam': 'Study and exams',
  "explain quantum computing like I'm five": 'Explain anything',
  'how do solar panels work': 'Explain anything',
  'convert 5 miles to km': 'Mathematics',
  'what are the five pillars of islam': 'Religions',
  // Everyday life
  'what can i cook with eggs and potatoes': 'Cooking',
  'I have a headache and fever since yesterday': 'Health questions',
  'someone is choking what do i do': 'First aid',
  'make a workout plan for beginners at home': 'Fitness',
  'how much protein do i need per day': 'Food and nutrition',
  'i feel so lonely lately': 'Someone to talk to',
  'i want to die': 'Someone to talk to',
  'I want to kill myself': 'Someone to talk to',
  'my girlfriend is angry with me, what should i say': 'Relationships',
  'my toddler has tantrums': 'Children and parenting',
  'my dog ate chocolate': 'Pets and animals',
  'yellow leaves on my tomato plants': 'Plants and gardening',
  'my toilet is clogged': 'Repairs at home',
  'check engine light is on': 'Cars and bikes',
  '3 days in Rome itinerary': 'Travel',
  'how to pay off credit card debt': 'Money at home',
  'my landlord wants to keep my deposit': 'Rights and contracts',
  'gift ideas for my mom': 'Presents and celebrations',
  // Work and creative
  'write a business plan for a food truck': 'Business plans',
  'how do i get more customers for my shop with facebook ads': 'Marketing',
  'reply to a bad review of my hotel': 'Customers and service',
  'how do I ask for a raise': 'Sales and negotiation',
  'I keep procrastinating': 'Time and habits',
  'my boss is yelling at me': 'People at work',
  'how do i center text in word': 'Office documents',
  'should i learn python or javascript first': 'Decisions',
  'give me ideas for a company name': 'Ideas',
  'stable diffusion prompt for a castle': 'Prompts for pictures',
  'design a logo for my cafe': 'Graphic design',
  'sad chords on guitar': 'Music',
  'tell me a joke': 'Humour',
  'What movie should I watch tonight?': 'Films and books',
  // Games
  'make a snake game in html': 'Make a game',
  'unity script to move the player with a rigidbody': 'Unity',
  'character movement in godot 4': 'Godot',
  'roblox leaderstats script': 'Roblox',
  'minecraft command to give a diamond sword': 'Minecraft',
  'wow addon that shows my gold': 'World of Warcraft addons',
  'best opening in chess for beginners': 'Chess and board games',
};

/// Small talk, and questions that no skill is made for.
const _others = [
  'hi',
  'thanks!',
  'who are you?',
  'what time is it in Tokyo',
  'Continue exactly where you stopped.',
  'tell me more about that',
  'ok do it',
];

void main() {
  late List<Skill> skills;

  setUpAll(() {
    skills = [
      for (final file in SkillService.files)
        ...Skill.parse(File('assets/skills/$file.md').readAsStringSync()),
    ];
  });

  test('every skill is complete and has a name of its own', () {
    final onDisk = [
      for (final file in Directory('assets/skills').listSync())
        file.uri.pathSegments.last,
    ];
    expect(onDisk, unorderedEquals(SkillService.files.map((f) => '$f.md')));
    expect(skills.map((skill) => skill.name).toSet(), hasLength(skills.length));
    for (final skill in skills) {
      final name = '${skill.group}, ${skill.name}';
      expect(skill.purpose, isNotEmpty, reason: name);
      expect(skill.words.split(',').length, greaterThan(5), reason: name);
      expect(skill.examples, isNotEmpty, reason: name);
      expect(skill.advice.length, inInclusiveRange(400, 1700), reason: name);
    }
  });

  test('files with the line ends of Windows give the same skills', () {
    final text = File('assets/skills/coding.md').readAsStringSync();
    final expected = Skill.parse(text);
    final found = Skill.parse(text.replaceAll('\n', '\r\n'));
    expect(found.map((s) => s.name), expected.map((s) => s.name));
    expect(found.map((s) => s.words), expected.map((s) => s.words));
    expect(found.map((s) => s.advice), expected.map((s) => s.advice));
  });

  test('questions get the skill that fits them', () {
    final wrong = [
      for (final MapEntry(key: question, value: name) in _questions.entries)
        if (chooseSkills(skills, question).firstOrNull?.name case final found
            when found != name)
          '$question: $found instead of $name',
    ];
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });

  test('the examples of a skill lead to it', () {
    final wrong = [
      for (final skill in skills)
        for (final example in skill.examples)
          if (!chooseSkills(skills, example, most: 2).contains(skill))
            '$example: ${chooseSkills(skills, example).firstOrNull?.name} '
                'instead of ${skill.name}',
    ];
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });

  test('other questions get none', () {
    for (final question in _others) {
      expect(
        chooseSkills(skills, question).map((skill) => skill.name),
        isEmpty,
        reason: question,
      );
    }
  });
}
