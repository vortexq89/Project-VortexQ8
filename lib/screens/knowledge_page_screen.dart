import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/chat_controller.dart';
import '../controllers/navigation.dart';
import '../models/attachment_model.dart';
import '../services/attachment_reader.dart';
import '../services/knowledge_search.dart';
import '../services/knowledge_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/formatted_text.dart';

/// Shows a whole page of the library.
class KnowledgePageScreen extends StatefulWidget {
  final KnowledgePassage passage;

  const KnowledgePageScreen(this.passage, {super.key});

  @override
  State<KnowledgePageScreen> createState() => _KnowledgePageScreenState();
}

class _KnowledgePageScreenState extends State<KnowledgePageScreen> {
  late final Future<String> _text = KnowledgeService.readPage(widget.passage);

  String get _title {
    final title = widget.passage.section.split(' › ').first;
    return title.isEmpty ? widget.passage.document : title;
  }

  /// Takes the page to a new chat, where any question can be about it.
  void _ask(String text) {
    Get.find<ChatController>()
      ..newChat()
      ..pendingAttachments.add(
        AttachmentModel(
          name: _title,
          text: text.substring(0, safeCut(text, maxAttachmentCharacters)),
          fullLength: text.length,
        ),
      );
    currentPage.value = AppPage.chat;
    Get.back<void>();
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.passage.source;
    return Scaffold(
      body: FutureBuilder(
        future: _text,
        builder: (context, snapshot) {
          final text = snapshot.data;
          return PageFrame(
            title: _title,
            description: source.isEmpty ? 'Your files' : 'From $source',
            canGoBack: true,
            actions: [
              if (text != null)
                FilledButton.icon(
                  onPressed: () => _ask(text),
                  icon: const Icon(Icons.forum_outlined, size: 18),
                  label: const Text('Ask about this page'),
                ),
            ],
            children: [
              if (snapshot.hasError)
                Text(
                  'The page could not be read. ${errorText(snapshot.error!)}',
                  style: TextStyle(color: context.c.danger),
                ),
              for (final part in partsOfPage(text ?? ''))
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: FormattedText(part),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Cuts Markdown between paragraphs, because drawing a long page at once would
/// take seconds.
List<String> partsOfPage(String text, {int size = 3000}) {
  final parts = <String>[];
  final part = StringBuffer();
  var inCode = false;
  for (final line in text.split('\n')) {
    if (line.trimLeft().startsWith('```')) inCode = !inCode;
    if (part.length > size && line.isEmpty && !inCode) {
      parts.add(part.toString());
      part.clear();
    } else {
      part.writeln(line);
    }
  }
  if (part.toString().trim().isNotEmpty) parts.add(part.toString());
  return parts;
}
