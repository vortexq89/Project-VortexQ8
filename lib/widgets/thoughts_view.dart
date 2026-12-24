import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'formatted_text.dart';

/// What the model thought before its answer. It is folded, because the answer
/// is what matters.
class ThoughtsView extends StatefulWidget {
  final String thoughts;
  final int seconds;
  final bool isThinking;

  const ThoughtsView({
    super.key,
    required this.thoughts,
    required this.seconds,
    required this.isThinking,
  });

  @override
  State<ThoughtsView> createState() => _ThoughtsViewState();
}

class _ThoughtsViewState extends State<ThoughtsView> {
  bool _isOpen = false;

  String get _title {
    final seconds = widget.seconds;
    final time = seconds < 60
        ? '$seconds ${seconds == 1 ? 'second' : 'seconds'}'
        : '${seconds ~/ 60} min ${seconds % 60} s';
    if (widget.isThinking) return seconds < 1 ? 'Thinking' : 'Thinking, $time';
    return seconds < 1 ? 'Thought for a moment' : 'Thought for $time';
  }

  @override
  Widget build(BuildContext context) {
    final colours = context.c;
    final faint = TextStyle(fontSize: 13.5, height: 1.5, color: colours.faint);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectionContainer.disabled(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                button: true,
                expanded: _isOpen,
                child: InkWell(
                  onTap: () => setState(() => _isOpen = !_isOpen),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.lightbulb_outline_rounded,
                          size: 17,
                          color: colours.muted,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _title,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: colours.muted,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _isOpen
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
            ),
          ),
          if (_isOpen)
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.only(left: 14),
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: colours.line, width: 2)),
              ),
              child: FormattedText(widget.thoughts.trim(), isFaint: true),
            )
          else if (widget.isThinking)
            // Shows that something is going on.
            Text(
              lastWords(widget.thoughts),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: faint,
            ),
        ],
      ),
    );
  }
}

/// The end of [thoughts], starting with a whole sentence where one is near.
String lastWords(String thoughts, {int length = 160}) {
  final text = thoughts
      .replaceAll(RegExp(r'[*#`]+'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (text.length <= length) return text;
  final end = text.substring(text.length - length);
  final sentence = end.indexOf(RegExp(r'(?<=[.!?:] )\S'));
  if (sentence >= 0 && sentence < length ~/ 2) return end.substring(sentence);
  final word = end.indexOf(' ');
  return '…${end.substring(word + 1)}';
}
