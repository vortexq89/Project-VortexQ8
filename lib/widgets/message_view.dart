import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/chat_controller.dart';
import '../models/attachment_model.dart';
import '../models/message_model.dart';
import '../services/llm_service.dart';
import '../theme/app_theme.dart';
import 'attachment_chip.dart';
import 'common.dart';
import 'formatted_text.dart';
import 'thoughts_view.dart';
import 'vortex_mark.dart';

/// One message. The user's own stand at the right in a raised shape, and
/// answers take the full width like a page.
class MessageView extends StatelessWidget {
  final MessageModel message;
  final bool isBeingWritten;

  /// Writes the answer again. Only for the last message of a chat.
  final VoidCallback? onRetry;

  /// Asks for the rest of an answer that was cut off.
  final VoidCallback? onContinue;

  const MessageView({
    super.key,
    required this.message,
    this.isBeingWritten = false,
    this.onRetry,
    this.onContinue,
  });

  @override
  Widget build(BuildContext context) =>
      message.isUser ? _question(context) : _answer(context);

  Widget _question(BuildContext context) {
    final files = [
      for (final file in message.attachments)
        if (file.isFile) file,
    ];
    final help = [
      for (final file in message.attachments)
        if (!file.isFile && file.usedLength > 0) file,
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (files.isNotEmpty) ...[_chips(files), const SizedBox(height: 8)],
          if (message.content.isNotEmpty)
            Container(
              margin: EdgeInsets.only(left: isWide(context) ? 120 : 40),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                color: context.c.raised,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(4),
                ),
              ),
              child: Text(
                message.content,
                style: const TextStyle(fontSize: 15, height: 1.5),
              ),
            ),
          if (help.isNotEmpty) ...[const SizedBox(height: 8), _Help(help)],
        ],
      ),
    );
  }

  Widget _answer(BuildContext context) {
    final error = message.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message.thoughts.isNotEmpty)
            ThoughtsView(
              thoughts: message.thoughts,
              seconds: message.secondsOfThought,
              isThinking: isBeingWritten && message.content.isEmpty,
            ),
          if (message.content.isNotEmpty) FormattedText(message.content),
          if (error != null)
            Text(
              error,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: context.c.danger,
              ),
            ),
          if (message.isCut && onContinue != null)
            SelectionContainer.disabled(child: _cutNote(context)),
          const SizedBox(height: 8),
          SelectionContainer.disabled(
            child: isBeingWritten ? _activity(context) : _actions(context),
          ),
        ],
      ),
    );
  }

  Widget _cutNote(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text(
            'The answer stops here, because the context length is used up.',
            style: TextStyle(fontSize: 13, color: context.c.warning),
          ),
          OutlinedButton(onPressed: onContinue, child: const Text('Continue')),
        ],
      ),
    );
  }

  Widget _activity(BuildContext context) {
    final llm = Get.find<LlmService>();
    final chats = Get.find<ChatController>();
    return Obx(() {
      final isWaiting = chats.isWaiting.value;
      final speed = isWaiting ? 0.0 : llm.tokensPerSecond.value;
      final read = (llm.readingProgress.value * 100).round();
      return Row(
        children: [
          VortexMark(size: 24, isTurning: !isWaiting, tokensPerSecond: speed),
          const SizedBox(width: 10),
          Text(
            isWaiting
                ? 'The model is still busy. Your answer comes next'
                : message.content.isNotEmpty || message.thoughts.isNotEmpty
                ? '${speed.toStringAsFixed(1)} tokens a second'
                : read > 0
                ? 'Reading your message, $read%'
                : 'Reading your message',
            style: TextStyle(fontSize: 13, color: context.c.faint),
          ),
        ],
      );
    });
  }

  Widget _actions(BuildContext context) {
    final speed = message.tokensPerSecond;
    return Transform.translate(
      // Puts the icon itself, and not its button, in line with the text
      offset: const Offset(-10, 0),
      child: _actionRow(context, speed),
    );
  }

  Widget _actionRow(BuildContext context, double? speed) {
    return Row(
      children: [
        if (message.content.isNotEmpty)
          IconButton(
            onPressed: () => copyText(message.content, 'Answer copied.'),
            icon: const Icon(Icons.copy_rounded, size: 17),
            tooltip: 'Copy answer',
          ),
        if (onRetry != null)
          IconButton(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 19),
            tooltip: 'Answer again',
          ),
        if (speed != null) ...[
          const SizedBox(width: 6),
          Text(
            '${speed.toStringAsFixed(1)} tokens a second',
            style: TextStyle(fontSize: 12, color: context.c.faint),
          ),
        ],
      ],
    );
  }
}

Widget _chips(List<AttachmentModel> files) => Wrap(
  alignment: WrapAlignment.end,
  spacing: 6,
  runSpacing: 6,
  children: [for (final file in files) AttachmentChip(attachment: file)],
);

/// What the app added to a question: skills, and the passages that it found.
class _Help extends StatefulWidget {
  final List<AttachmentModel> help;

  const _Help(this.help);

  @override
  State<_Help> createState() => _HelpState();
}

class _HelpState extends State<_Help> {
  bool _showsPassages = false;

  @override
  Widget build(BuildContext context) {
    final passages = [
      for (final file in widget.help)
        if (file.isPassage) file,
    ];
    final colours = context.c;
    return SelectionContainer.disabled(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final file in widget.help)
                if (file.isSkill) AttachmentChip(attachment: file),
              if (passages.isNotEmpty)
                Material(
                  color: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                    side: BorderSide(color: colours.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () =>
                        setState(() => _showsPassages = !_showsPassages),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            size: 16,
                            color: colours.muted,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            passages.length == 1
                                ? '1 passage from the library'
                                : '${passages.length} passages from the '
                                      'library',
                            style: const TextStyle(fontSize: 13),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            _showsPassages
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 18,
                            color: colours.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (_showsPassages) ...[const SizedBox(height: 6), _chips(passages)],
        ],
      ),
    );
  }
}
