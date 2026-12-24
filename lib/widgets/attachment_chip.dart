import 'package:flutter/material.dart';

import '../models/attachment_model.dart';
import '../theme/app_theme.dart';
import 'formatted_text.dart';

/// Shows an attached file, and a note when only a part of it was used.
///
/// Passages from the library and skills open when they are tapped.
class AttachmentChip extends StatelessWidget {
  final AttachmentModel attachment;
  final VoidCallback? onRemove;

  const AttachmentChip({super.key, required this.attachment, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final isFile = attachment.isFile;
    // Before a file is sent, it is not known how much of it will be used.
    final isShortened = isFile && onRemove == null && !attachment.isComplete;
    final remove = onRemove;

    return Material(
      color: isFile ? context.c.raised : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: isFile ? BorderSide.none : BorderSide(color: context.c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isFile ? null : () => _show(context),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 280),
          padding: EdgeInsets.fromLTRB(10, 7, remove == null ? 10 : 4, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                attachment.isSkill
                    ? Icons.auto_awesome_rounded
                    : attachment.isPassage
                    ? Icons.menu_book_rounded
                    : Icons.description_outlined,
                size: 16,
                color: context.c.muted,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      attachment.isSkill
                          ? 'Skill: ${attachment.name}'
                          : attachment.shortName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                    if (isShortened)
                      Text(
                        attachment.usedPercent == 0
                            ? 'Too long for this model, not used'
                            : 'Too long, first ${attachment.usedPercent}% used',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.c.warning,
                        ),
                      ),
                  ],
                ),
              ),
              if (remove != null)
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16),
                  onPressed: remove,
                  tooltip: 'Remove',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _show(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(attachment.name),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: SelectionArea(child: FormattedText(attachment.text)),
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
