import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:get/get.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

import '../controllers/chat_controller.dart';
import '../models/message_model.dart';
import '../services/llm_service.dart';
import '../theme/app_theme.dart';
import 'attachment_chip.dart';
import 'code_block.dart';
import 'common.dart';
import 'formula.dart';
import 'table_columns.dart';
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
        if (!file.isPassage) file,
    ];
    final passages = [
      for (final file in message.attachments)
        if (file.isPassage && file.usedLength > 0) file,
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
          if (passages.isNotEmpty) ...[
            const SizedBox(height: 10),
            SelectionContainer.disabled(
              child: Text(
                'Found in your knowledge library',
                style: TextStyle(fontSize: 12, color: context.c.faint),
              ),
            ),
            const SizedBox(height: 6),
            _chips(passages),
          ],
        ],
      ),
    );
  }

  Widget _chips(List files) => Wrap(
    alignment: WrapAlignment.end,
    spacing: 6,
    runSpacing: 6,
    children: [for (final file in files) AttachmentChip(attachment: file)],
  );

  Widget _answer(BuildContext context) {
    final error = message.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message.content.isNotEmpty)
            LayoutBuilder(
              builder: (context, space) => _markdown(context, space.maxWidth),
            ),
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
                : message.content.isNotEmpty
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

  Widget _markdown(BuildContext context, double width) {
    final colours = context.c;
    final body = TextStyle(
      fontFamily: AppFonts.body,
      fontSize: 15.5,
      height: 1.6,
      color: colours.text,
    );
    TextStyle heading(double size) => TextStyle(
      fontFamily: AppFonts.display,
      fontSize: size,
      height: 1.3,
      fontWeight: FontWeight.w600,
      color: colours.text,
    );
    return MarkdownBody(
      data: message.content,
      inlineSyntaxes: [FormulaSyntax()],
      blockSyntaxes: const [FormulaBlockSyntax()],
      builders: {
        'pre': _CodeBuilder(),
        'formula': FormulaBuilder(style: body),
        'formula_block': FormulaBuilder(style: body, isBlock: true),
      },
      onTapLink: (_, address, _) => openLink(address),
      // Loading a picture would tell its server that this chat exists.
      imageBuilder: (address, _, description) => TextButton(
        onPressed: () => openLink(address.toString()),
        child: Text('Picture: ${description ?? address}'),
      ),
      styleSheet: MarkdownStyleSheet(
        p: body,
        pPadding: EdgeInsets.zero,
        blockSpacing: 14,
        h1: heading(23),
        h2: heading(20),
        h3: heading(17.5),
        h4: heading(16),
        h5: heading(15.5),
        h6: heading(15.5),
        h1Padding: const EdgeInsets.only(top: 8),
        h2Padding: const EdgeInsets.only(top: 6),
        h3Padding: const EdgeInsets.only(top: 4),
        strong: const TextStyle(fontWeight: FontWeight.w700),
        em: const TextStyle(fontStyle: FontStyle.italic),
        del: const TextStyle(decoration: TextDecoration.lineThrough),
        a: TextStyle(
          color: colours.accent,
          decoration: TextDecoration.underline,
          decorationColor: colours.accent,
        ),
        code: TextStyle(
          fontFamily: AppFonts.code,
          fontFeatures: AppFonts.codeFeatures,
          fontSize: 13.5,
          color: colours.text,
          backgroundColor: colours.raised,
        ),
        codeblockDecoration: const BoxDecoration(),
        codeblockPadding: EdgeInsets.zero,
        listBullet: body.copyWith(color: colours.muted),
        listIndent: 26,
        blockquote: body.copyWith(color: colours.muted),
        blockquotePadding: const EdgeInsets.fromLTRB(16, 2, 0, 2),
        blockquoteDecoration: BoxDecoration(
          border: Border(left: BorderSide(color: colours.line, width: 3)),
        ),
        tableHead: body.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
        tableBody: body.copyWith(fontSize: 14),
        tableHeadAlign: TextAlign.left,
        tableVerticalAlignment: TableCellVerticalAlignment.top,
        tableBorder: TableBorder(
          horizontalInside: BorderSide(color: colours.line),
          bottom: BorderSide(color: colours.line),
        ),
        tableColumnWidth: FittedColumns(width),
        tableCellsPadding: const EdgeInsets.fromLTRB(0, 8, 24, 8),
        tableCellsDecoration: const BoxDecoration(),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(color: colours.line)),
        ),
      ),
    );
  }
}

/// Opens a web address in the browser. Other kinds of links do nothing, since
/// a model could write one that starts another program.
Future<void> openLink(String? address) async {
  final link = Uri.tryParse(address ?? '');
  if (link == null ||
      !const ['http', 'https', 'mailto'].contains(link.scheme)) {
    return;
  }
  try {
    if (await launchUrl(link, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  await copyText(link.toString(), 'No browser opened. The link is copied.');
}

class _CodeBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final code = element.children?.whereType<md.Element>().firstOrNull;
    final kind = code?.attributes['class'] ?? '';
    return CodeBlock(
      code: element.textContent.trimRight(),
      language: kind.replaceFirst('language-', ''),
    );
  }
}
