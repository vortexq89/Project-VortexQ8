import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../models/file_size.dart';
import '../services/attachment_reader.dart';
import '../services/knowledge_search.dart';
import '../services/knowledge_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'knowledge_page_screen.dart';

/// Shows the library, which the AI uses and anyone can search and read.
class KnowledgeScreen extends StatefulWidget {
  const KnowledgeScreen({super.key});

  @override
  State<KnowledgeScreen> createState() => _KnowledgeScreenState();
}

class _KnowledgeScreenState extends State<KnowledgeScreen> {
  final _knowledge = Get.find<KnowledgeService>();
  final _words = TextEditingController();
  Timer? _typing;
  bool _isAdding = false;

  /// The pages that were found, or null when nothing is looked for.
  List<KnowledgePassage>? _found;

  @override
  void dispose() {
    _typing?.cancel();
    _words.dispose();
    super.dispose();
  }

  void _look(String words) {
    _typing?.cancel();
    if (words.trim().isEmpty) {
      setState(() => _found = null);
      return;
    }
    _typing = Timer(const Duration(milliseconds: 250), () async {
      try {
        final found = await _knowledge.browse(words);
        if (mounted && _words.text == words) setState(() => _found = found);
      } catch (e) {
        notify('The library could not be searched. ${errorText(e)}');
      }
    });
  }

  Future<void> _addFiles() async {
    setState(() => _isAdding = true);
    final errors = <String>[];
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: true);
      for (final file in result?.files ?? const <PlatformFile>[]) {
        try {
          await _knowledge.add(file.path!, name: file.name);
        } on AttachmentException catch (e) {
          errors.add('${file.name}: ${e.message}');
        } catch (_) {
          errors.add('${file.name}: The file could not be added.');
        } finally {
          await deletePickerCopy(file.path);
        }
      }
    } catch (e) {
      errors.add(errorText(e));
    }
    if (!mounted) return;
    setState(() => _isAdding = false);
    if (errors.isNotEmpty) notify(errors.join('\n'), isError: true);
  }

  Future<void> _remove(KnowledgeDocument document) async {
    final confirmed = await confirm(
      title: 'Remove from the library?',
      message:
          'The AI will no longer look things up in ${document.name}. '
          'Your own copy of the file is not touched.',
      action: 'Remove',
      isDangerous: true,
    );
    if (confirmed) await _knowledge.remove(document);
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return Obx(() {
      final pages = _knowledge.pages;
      return PageFrame(
        title: 'Knowledge',
        description: pages == 0
            ? 'Before each answer, the AI looks for passages about your '
                  'question in your files. The search happens on this device.'
            : 'This library comes with the app and needs no internet. Before '
                  'each answer, the AI reads what it says about your question.',
        actions: [
          OutlinedButton.icon(
            onPressed: _isAdding ? null : _addFiles,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(_isAdding ? 'Adding' : 'Add your own files'),
          ),
        ],
        children: [
          if (pages > 0 || _knowledge.documents.isNotEmpty)
            TextField(
              controller: _words,
              onChanged: _look,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: pages == 0
                    ? 'Search your files'
                    : 'Search ${groupedDigits(pages)} pages',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: found == null
                    ? null
                    : IconButton(
                        onPressed: () {
                          _words.clear();
                          _look('');
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                        tooltip: 'Clear',
                      ),
              ),
            ),
          const SizedBox(height: 20),
          if (found != null) ..._results(found) else ..._library(),
        ],
      );
    });
  }

  List<Widget> _results(List<KnowledgePassage> found) => [
    if (found.isEmpty)
      const ListRow(
        title: 'No page has these words',
        description: 'Try other words, or fewer of them.',
      ),
    for (final passage in found)
      ListRow(
        title: passage.section.isEmpty ? passage.document : passage.section,
        label: passage.source.isEmpty ? 'Your files' : passage.source,
        description: plainText(passage.text),
        onTap: () => Get.to<void>(() => KnowledgePageScreen(passage)),
      ),
  ];

  List<Widget> _library() {
    final groups = <String, List<KnowledgeSubject>>{};
    for (final subject in _knowledge.subjects) {
      groups.putIfAbsent(subject.group, () => []).add(subject);
    }
    return [
      SettingRow(
        title: 'Look things up while chatting',
        isCompact: true,
        child: Switch(
          value: _knowledge.isEnabled.value,
          onChanged: _knowledge.setEnabled,
        ),
      ),
      for (final MapEntry(key: group, value: subjects) in groups.entries) ...[
        const SizedBox(height: 24),
        SectionTitle(group),
        for (final subject in subjects) _subjectRow(subject),
      ],
      const SizedBox(height: 24),
      const SectionTitle('Your files'),
      if (_knowledge.documents.isEmpty)
        const ListRow(
          title: 'Nothing here yet',
          description:
              'You need no files of your own. If you have some that the AI '
              'should know, such as notes, manuals or code, add them here as '
              'text or PDF.',
        ),
      for (final document in _knowledge.documents)
        ListRow(
          title: document.name,
          description: formatSize(document.bytes),
          trailing: IconButton(
            onPressed: () => _remove(document),
            icon: const Icon(Icons.delete_outline_rounded),
            tooltip: 'Remove ${document.name}',
          ),
        ),
    ];
  }

  Widget _subjectRow(KnowledgeSubject subject) {
    final isOn = _knowledge.isOn(subject);
    return ListRow(
      title: subject.name,
      label: '${groupedDigits(subject.pages)} pages',
      description: subject.description,
      isFaint: !isOn || !_knowledge.isEnabled.value,
      onTap: () => _showSources(subject),
      trailing: Switch(
        value: isOn,
        onChanged: _knowledge.isEnabled.value
            ? (value) => _knowledge.setOn(subject, value)
            : null,
      ),
    );
  }

  void _showSources(KnowledgeSubject subject) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(subject.name),
        content: SizedBox(
          width: 560,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(
                'Who wrote these pages, and under which license they are '
                'shared:',
                style: TextStyle(color: context.c.muted),
              ),
              const SizedBox(height: 12),
              for (final source in subject.sources)
                ListRow(
                  title: source.name,
                  description: [
                    if (source.credit.isNotEmpty) source.credit,
                    if (source.license.isNotEmpty) source.license,
                  ].join('\n'),
                  onTap: source.address.isEmpty
                      ? null
                      : () => openLink(source.address),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

/// The start of a Markdown text without its marks, for a preview.
String plainText(String markdown, {int length = 220}) {
  final text = markdown
      .replaceAll(RegExp(r'^\s*(?:```.*|#+ |[-*] |> )', multiLine: true), '')
      .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAll(RegExp(r'[*`|]+'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (text.length <= length) return text;
  final end = text.lastIndexOf(' ', length);
  return '${text.substring(0, end < length ~/ 2 ? length : end)}…';
}
