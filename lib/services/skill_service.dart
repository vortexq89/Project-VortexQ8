import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../models/attachment_model.dart';
import 'chat_storage_service.dart';
import 'knowledge_question.dart';
import 'knowledge_words.dart';

/// A thing that questions for a skill mention, such as `buffer overflow`.
class _Mark {
  final List<int> words;

  /// Whether it also stands in other questions, so that one is not enough.
  final bool isWeak;

  const _Mark(this.words, {required this.isWeak});

  double get weight =>
      isWeak ? (words.length > 1 ? 0.75 : 0.5) : 1 + 0.5 * (words.length - 1);
}

/// Knows how a kind of question is answered well. The model gets this advice
/// together with the question.
class Skill {
  final String name;
  final String group;

  /// What it is for, such as `Writing and fixing Python code`.
  final String purpose;
  final String advice;
  final List<String> examples;

  /// What questions for it mention, as the user of the app wrote it.
  final String words;

  /// What questions for it may look like, such as a calculation.
  final RegExp? pattern;

  /// The ids of the subjects in the library that help most.
  final Set<String> subjects;

  /// Whether the answer needs facts. A story does not.
  final bool needsFacts;

  /// Whether it is only for questions that no other skill fits.
  final bool isGeneral;
  final bool isOwn;

  late final List<_Mark> _marks = [
    for (final part in words.split(','))
      if (_hashes(part) case final hashes when hashes.isNotEmpty)
        _Mark(hashes, isWeak: part.trimRight().endsWith('?')),
  ]..sort((a, b) => b.weight.compareTo(a.weight));

  Skill({
    required this.name,
    this.group = 'Your skills',
    this.purpose = '',
    required this.advice,
    this.examples = const [],
    this.words = '',
    this.pattern,
    this.subjects = const {},
    this.needsFacts = true,
    this.isGeneral = false,
    this.isOwn = false,
  });

  /// Reads the skills of a group. In its Markdown the group has the first
  /// heading, and each skill a smaller one, with lines such as
  /// `Words: python, pip` before the advice. A word with a question mark is a
  /// weak sign, which takes a second one.
  static List<Skill> parse(String markdown) {
    final parts = markdown
        .replaceAll('\r\n', '\n')
        .split(RegExp(r'^## ', multiLine: true));
    final group = parts.first.trim().replaceFirst(RegExp(r'^#\s*'), '');
    return [
      for (final part in parts.skip(1))
        _parse(part, group.split('\n').first.trim()),
    ];
  }

  static final _setting = RegExp(r'^([A-Z][a-z ]+): (.+)$');

  static Skill _parse(String part, String group) {
    final lines = part.split('\n');
    final settings = <String, List<String>>{};
    var i = 1;
    for (; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) {
        if (settings.isEmpty) continue;
        break;
      }
      final match = _setting.firstMatch(lines[i]);
      if (match == null) break;
      settings.putIfAbsent(match[1]!, () => []).add(match[2]!.trim());
    }
    return Skill(
      name: lines.first.trim(),
      group: group,
      purpose: settings['For']?.join(' ') ?? '',
      words: settings['Words']?.join(', ') ?? '',
      pattern: switch (settings['Pattern']) {
        [final pattern] => RegExp(pattern, caseSensitive: false),
        _ => null,
      },
      examples: settings['Example'] ?? const [],
      subjects: {...?settings['Subjects']?.join(', ').split(RegExp(r',\s*'))},
      needsFacts: settings['Facts']?.first != 'no',
      isGeneral: settings['General']?.first == 'yes',
      advice: lines.skip(i).join('\n').trim(),
    );
  }

  factory Skill.fromJson(Map<dynamic, dynamic> json) => Skill(
    name: json['name'] as String,
    words: json['words'] as String,
    advice: json['advice'] as String,
    isOwn: true,
  );

  Map<String, String> toJson() => {
    'name': name,
    'words': words,
    'advice': advice,
  };

  AttachmentModel toAttachment() =>
      AttachmentModel(name: name, text: advice, isSkill: true);

  static List<int> _hashes(String text) {
    final hashes = <int>[];
    forEachWord(utf8.encode(text), (hash, _, _) => hashes.add(hash));
    return hashes;
  }
}

/// Picks up to [most] of [skills] that fit [question], the best one first.
List<Skill> chooseSkills(
  Iterable<Skill> skills,
  String question, {
  int most = 1,
}) {
  const longestPart = 500;
  // What someone wants stands at the start or the end of a long message.
  final text = question.length <= 2 * longestPart
      ? question
      : '${question.substring(0, longestPart)} \n '
            '${question.substring(question.length - longestPart)}';
  final places = <int, List<int>>{};
  var count = 0;
  for (final hash in Skill._hashes(text)) {
    places.putIfAbsent(hash, () => []).add(count++);
  }

  /// The places of the words of [mark], or an empty list.
  List<int> find(_Mark mark) {
    for (final start in places[mark.words.first] ?? const <int>[]) {
      final found = [
        for (final (i, hash) in mark.words.indexed)
          if (places[hash]?.contains(start + i) ?? false) start + i,
      ];
      if (found.length == mark.words.length) return found;
    }
    return const [];
  }

  final fitting = <({Skill skill, double score, Set<int> places})>[];
  for (final skill in skills) {
    var score = 0.0;
    final used = <int>{};
    for (final mark in skill._marks) {
      final found = find(mark);
      if (found.isEmpty || used.containsAll(found)) continue;
      used.addAll(found);
      score += mark.weight;
    }
    if (skill.pattern?.hasMatch(text) ?? false) score += 1;
    if (score < 1) continue;
    if (used.isNotEmpty) {
      // Most people name first what matters most.
      final first = used.reduce((a, b) => a < b ? a : b);
      score += 0.3 / (1 + first / 4);
    }
    fitting.add((skill: skill, score: score, places: used));
  }
  fitting.sort((a, b) => b.score.compareTo(a.score));
  if (fitting.any((fit) => !fit.skill.isGeneral)) {
    fitting.removeWhere((fit) => fit.skill.isGeneral);
  }

  final chosen = <Skill>[];
  final known = <int>{};
  for (final fit in fitting) {
    if (chosen.length == most) break;
    // Another skill for the same words would only repeat the first one.
    if (chosen.isNotEmpty && known.containsAll(fit.places)) continue;
    chosen.add(fit.skill);
    known.addAll(fit.places);
  }
  return chosen;
}

/// Has the skills that come with the app, and those that the user wrote.
class SkillService extends GetxService {
  final skills = <Skill>[].obs;

  /// The names of the skills that the user switched off.
  final off = <String>{}.obs;
  final isEnabled = true.obs;

  ChatStorageService get _storage => Get.find<ChatStorageService>();

  static const files = [
    'coding',
    'data',
    'systems',
    'writing',
    'study',
    'everyday',
    'work',
    'creative',
    'games',
  ];

  Future<SkillService> init() async {
    isEnabled.value = _storage.useSkills;
    off.addAll(_storage.skillsOff);
    final texts = await Future.wait([
      for (final file in files) rootBundle.loadString('assets/skills/$file.md'),
    ]);
    skills.value = [
      for (final skill in _storage.ownSkills) Skill.fromJson(skill),
      for (final text in texts) ...Skill.parse(text),
    ];
    return this;
  }

  Skill? named(String name) =>
      skills.firstWhereOrNull((skill) => skill.name == name);

  /// Whether there is a skill with this [name] that is not switched off.
  bool has(String name) => !off.contains(name) && named(name) != null;

  void setEnabled(bool value) {
    isEnabled.value = value;
    _storage.useSkills = value;
  }

  bool isOn(Skill skill) => !off.contains(skill.name);

  void setOn(Skill skill, bool value) {
    value ? off.remove(skill.name) : off.add(skill.name);
    _storage.skillsOff = off.toList();
  }

  /// Adds a skill of the user, in place of [old] when it was changed.
  void save(Skill skill, {Skill? old}) {
    skills.removeWhere(
      (other) => other.isOwn && (other == old || other.name == skill.name),
    );
    skills.insert(0, skill);
    _saveOwn();
  }

  void delete(Skill skill) {
    skills.remove(skill);
    _saveOwn();
  }

  void _saveOwn() => _storage.ownSkills = [
    for (final skill in skills)
      if (skill.isOwn) skill.toJson(),
  ];

  /// Up to [most] skills for [question]. "Make it shorter" goes on with what
  /// the questions [earlier] in the chat were about.
  List<Skill> choose(
    String question, {
    List<String> earlier = const [],
    int most = 1,
  }) {
    if (!isEnabled.value) return const [];
    final usable = skills.where(isOn);
    for (final text in [question, ...earlier.reversed]) {
      final chosen = chooseSkills(usable, text, most: most);
      if (chosen.isNotEmpty || !KnowledgeQuestion.goesOn(text)) return chosen;
    }
    return const [];
  }

  /// The skills that someone may mean who types [words], the best ones first.
  List<Skill> search(String words) {
    final parts = words.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((part) => part.isEmpty);
    int? rank(Skill skill) {
      final name = skill.name.toLowerCase();
      if (name.startsWith(words.toLowerCase().trim())) return 0;
      if (parts.every(name.contains)) return 1;
      final all = '$name ${skill.purpose} ${skill.group} ${skill.words}'
          .toLowerCase();
      return parts.every(all.contains) ? 2 : null;
    }

    final found = [
      for (final skill in skills)
        if (rank(skill) case final rank?) (skill: skill, rank: rank),
    ];
    return [
      for (var rank = 0; rank < 3; rank++)
        for (final match in found)
          if (match.rank == rank) match.skill,
    ];
  }

  @visibleForTesting
  void use(List<Skill> list) => skills.value = list;
}
