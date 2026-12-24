import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/chat_controller.dart';
import '../controllers/navigation.dart';
import '../services/skill_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/formatted_text.dart';

/// Shows what the app knows about good answers to many kinds of questions.
class SkillsScreen extends StatefulWidget {
  const SkillsScreen({super.key});

  @override
  State<SkillsScreen> createState() => _SkillsScreenState();
}

class _SkillsScreenState extends State<SkillsScreen> {
  final _skills = Get.find<SkillService>();
  final _words = TextEditingController();

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Future<void> _write([Skill? old]) async {
    final skill = await showDialog<Skill>(
      context: context,
      builder: (context) => _SkillEditor(old),
    );
    if (skill != null) _skills.save(skill, old: old);
  }

  Future<void> _delete(Skill skill) async {
    final confirmed = await confirm(
      title: 'Delete ${skill.name}?',
      message: 'This cannot be undone.',
      action: 'Delete',
      isDangerous: true,
    );
    if (confirmed) _skills.delete(skill);
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final count = _skills.skills.length;
      final found = _skills.search(_words.text);
      final groups = <String, List<Skill>>{};
      for (final skill in _words.text.trim().isEmpty ? _skills.skills : found) {
        groups.putIfAbsent(skill.group, () => []).add(skill);
      }
      return PageFrame(
        title: 'Skills',
        description:
            'A skill tells the model how an expert answers a kind of question. '
            'The app adds the one that fits. To choose one yourself, start a '
            'message with a slash.',
        actions: [
          OutlinedButton.icon(
            onPressed: _write,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Write your own'),
          ),
        ],
        children: [
          TextField(
            controller: _words,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search $count skills',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _words.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () => setState(_words.clear),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      tooltip: 'Clear',
                    ),
            ),
          ),
          const SizedBox(height: 20),
          if (_words.text.trim().isEmpty)
            SettingRow(
              title: 'Let the app choose a skill',
              isCompact: true,
              child: Switch(
                value: _skills.isEnabled.value,
                onChanged: _skills.setEnabled,
              ),
            ),
          if (groups.isEmpty)
            ListRow(
              title: 'No skill has these words',
              description: 'Write your own, and the app will use it.',
              onTap: _write,
            ),
          for (final MapEntry(key: group, value: skills) in groups.entries) ...[
            const SizedBox(height: 24),
            SectionTitle(group),
            for (final skill in skills) _row(skill),
          ],
        ],
      );
    });
  }

  Widget _row(Skill skill) {
    final isOn = _skills.isOn(skill);
    return ListRow(
      title: skill.name,
      description: skill.purpose.isEmpty
          ? skill.advice.split('\n').first
          : skill.purpose,
      isFaint: !isOn,
      onTap: () => _show(skill),
      trailing: Switch(
        value: isOn,
        onChanged: (value) => _skills.setOn(skill, value),
      ),
    );
  }

  void _use(BuildContext dialog, Skill skill, {String? question}) {
    Navigator.pop(dialog);
    Get.find<ChatController>()
      ..newChat()
      ..useSkill(skill)
      ..draft.value = question ?? '';
    currentPage.value = AppPage.chat;
  }

  void _show(Skill skill) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(skill.name),
        content: SizedBox(
          width: 600,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (skill.examples.isNotEmpty) ...[
                Text('Try it', style: TextStyle(color: context.c.muted)),
                for (final example in skill.examples)
                  InkWell(
                    onTap: () => _use(context, skill, question: example),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Expanded(child: Text(example)),
                          const SizedBox(width: 12),
                          Icon(
                            Icons.north_west_rounded,
                            size: 16,
                            color: context.c.accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
              ],
              Text(
                'What the model is told',
                style: TextStyle(color: context.c.muted),
              ),
              const SizedBox(height: 8),
              SelectionArea(child: FormattedText(skill.advice, isFaint: true)),
            ],
          ),
        ),
        actions: [
          if (skill.isOwn) ...[
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _delete(skill);
              },
              style: TextButton.styleFrom(foregroundColor: context.c.danger),
              child: const Text('Delete'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _write(skill);
              },
              child: const Text('Change'),
            ),
          ],
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () => _use(context, skill),
            child: const Text('Use in a new chat'),
          ),
        ],
      ),
    );
  }
}

/// Writes a new skill, or changes [old].
class _SkillEditor extends StatefulWidget {
  final Skill? old;

  const _SkillEditor(this.old);

  @override
  State<_SkillEditor> createState() => _SkillEditorState();
}

class _SkillEditorState extends State<_SkillEditor> {
  late final _name = TextEditingController(text: widget.old?.name);
  late final _words = TextEditingController(text: widget.old?.words);
  late final _advice = TextEditingController(text: widget.old?.advice);

  @override
  void dispose() {
    _name.dispose();
    _words.dispose();
    _advice.dispose();
    super.dispose();
  }

  /// Why it can't be saved as it is, or null.
  String? get _problem {
    final name = _name.text.trim();
    if (name.isEmpty || _advice.text.trim().isEmpty) return '';
    final other = Get.find<SkillService>().named(name);
    return other == null || other == widget.old
        ? null
        : 'There already is a skill with this name.';
  }

  void _save() => Navigator.pop(
    context,
    Skill(
      name: _name.text.trim(),
      words: _words.text.trim(),
      advice: _advice.text.trim(),
      isOwn: true,
    ),
  );

  @override
  Widget build(BuildContext context) {
    Widget field(
      String label,
      TextEditingController controller,
      String hint, {
      int lines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            minLines: lines,
            maxLines: lines == 1 ? 1 : 14,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: hint, hintMaxLines: 4),
          ),
        ],
      ),
    );

    final problem = _problem;
    return AlertDialog(
      title: Text(widget.old == null ? 'New skill' : 'Change the skill'),
      content: SizedBox(
        width: 600,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field('Name', _name, 'Letters to customers'),
              field(
                'Use it for questions with one of these words',
                _words,
                'customer, order number, refund',
              ),
              field(
                'What the model should know and do',
                _advice,
                'We sell bicycles. Answer in a friendly way, in at most 120 '
                    'words, and sign with "Your team".',
                lines: 6,
              ),
              if (problem != null && problem.isNotEmpty)
                Text(problem, style: TextStyle(color: context.c.danger)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: context.c.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: problem == null ? _save : null,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
