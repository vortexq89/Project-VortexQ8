import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../services/attachment_reader.dart';
import '../services/knowledge_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Lets the user choose which documents the AI can look things up in.
class KnowledgeScreen extends StatefulWidget {
  const KnowledgeScreen({super.key});

  @override
  State<KnowledgeScreen> createState() => _KnowledgeScreenState();
}

class _KnowledgeScreenState extends State<KnowledgeScreen> {
  final _knowledge = Get.find<KnowledgeService>();
  bool _isAdding = false;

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

  Future<void> _download(KnowledgePack pack) async {
    try {
      await _knowledge.downloadPack(pack);
      notify('${pack.name} is in your library.');
    } catch (e) {
      final reason = e is AttachmentException
          ? e.message
          : 'Check your connection and try again.';
      notify('${pack.name} was not downloaded. $reason', isError: true);
    }
  }

  Future<void> _remove(KnowledgeDocument document, String name) async {
    final confirmed = await confirm(
      title: 'Remove from the library?',
      message:
          'The AI will no longer look things up in $name. '
          'Your own copy of the file is not touched.',
      action: 'Remove',
      isDangerous: true,
    );
    if (confirmed) await _knowledge.remove(document);
  }

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Knowledge',
      description:
          'Before each answer, the AI looks for passages about your question '
          'in these documents. The search happens on this device.',
      actions: [
        FilledButton.icon(
          onPressed: _isAdding ? null : _addFiles,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(_isAdding ? 'Adding' : 'Add files'),
        ),
      ],
      children: [
        Obx(
          () => SettingRow(
            title: 'Look things up while chatting',
            isCompact: true,
            child: Switch(
              value: _knowledge.isEnabled.value,
              onChanged: _knowledge.setEnabled,
            ),
          ),
        ),
        const SizedBox(height: 28),
        const SectionTitle('Your library'),
        Obx(() {
          if (_knowledge.documents.isEmpty) {
            return _Row(
              title: 'Nothing here yet',
              description:
                  'Add text files or PDFs of your own, or download a '
                  'ready-made pack below.',
            );
          }
          return Column(
            children: [
              for (final document in _knowledge.documents)
                _documentRow(document),
            ],
          );
        }),
        Obx(() {
          final packs = [
            for (final pack in _knowledge.packs)
              if (!_knowledge.hasPack(pack)) pack,
          ];
          if (packs.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionTitle('Ready-made packs'),
                for (final pack in packs) _packRow(pack),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _documentRow(KnowledgeDocument document) {
    final pack = _knowledge.packOf(document);
    final name = pack?.name ?? document.name;
    final size = formatSize(document.bytes);
    return _Row(
      title: name,
      description: pack == null ? size : 'Ready-made pack, $size',
      trailing: IconButton(
        onPressed: () => _remove(document, name),
        icon: const Icon(Icons.delete_outline_rounded),
        tooltip: 'Remove $name',
      ),
    );
  }

  Widget _packRow(KnowledgePack pack) {
    final progress = _knowledge.downloads[pack.file];
    return _Row(
      title: pack.name,
      description: pack.description,
      progress: progress,
      trailing: OutlinedButton(
        onPressed: progress == null ? () => _download(pack) : null,
        child: Text(
          progress == null
              ? 'Download ${formatSize(pack.bytes)}'
              : '${(progress * 100).toInt()}%',
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String title;
  final String description;
  final Widget? trailing;
  final double? progress;

  const _Row({
    required this.title,
    required this.description,
    this.trailing,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.c.line)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: context.c.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              ?trailing,
            ],
          ),
          if (progress != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: LinearProgressIndicator(value: progress, minHeight: 4),
            ),
        ],
      ),
    );
  }
}

String formatSize(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).ceil()} KB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
