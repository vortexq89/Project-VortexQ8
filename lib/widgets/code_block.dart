import 'package:flutter/material.dart';
import 'package:highlight/highlight.dart' show Node, highlight;

import '../theme/app_theme.dart';
import 'common.dart';

/// Code in an answer, with its language, colours and a button to copy it.
class CodeBlock extends StatefulWidget {
  final String code;
  final String language;

  const CodeBlock({super.key, required this.code, this.language = ''});

  @override
  State<CodeBlock> createState() => _CodeBlockState();
}

class _CodeBlockState extends State<CodeBlock> {
  /// Colouring longer code would make a phone stutter while it is written.
  static const _longestToColour = 20000;

  /// Names that models use for languages the highlighter knows by another one.
  static const _aliases = {
    'c': 'cpp',
    'c++': 'cpp',
    'c#': 'cs',
    'csharp': 'cs',
    'html': 'xml',
    'js': 'javascript',
    'jsx': 'javascript',
    'ts': 'typescript',
    'tsx': 'typescript',
    'py': 'python',
    'python3': 'python',
    'rb': 'ruby',
    'rs': 'rust',
    'golang': 'go',
    'kt': 'kotlin',
    'sh': 'bash',
    'shell': 'bash',
    'zsh': 'bash',
    'console': 'bash',
    'ps1': 'powershell',
    'pwsh': 'powershell',
    'yml': 'yaml',
    'toml': 'ini',
    'asm': 'x86asm',
    'nasm': 'x86asm',
    'assembly': 'x86asm',
    'md': 'markdown',
    'objective-c': 'objectivec',
    'docker': 'dockerfile',
  };

  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.c.depth,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: SelectionContainer.disabled(
                    child: Text(
                      widget.language.isEmpty ? 'Code' : widget.language,
                      style: TextStyle(fontSize: 12, color: context.c.faint),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => copyText(widget.code, 'Code copied.'),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  tooltip: 'Copy code',
                ),
              ],
            ),
          ),
          Scrollbar(
            controller: _scroll,
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text.rich(
                TextSpan(children: _spans(context.c)),
                style: TextStyle(
                  fontFamily: AppFonts.code,
                  fontFeatures: AppFonts.codeFeatures,
                  fontSize: 13,
                  height: 1.55,
                  color: context.c.text,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<TextSpan> _spans(Palette colours) {
    final plain = [TextSpan(text: widget.code)];
    final name = widget.language.toLowerCase();
    if (name.isEmpty || widget.code.length > _longestToColour) return plain;
    try {
      final nodes = highlight
          .parse(widget.code, language: _aliases[name] ?? name)
          .nodes;
      if (nodes == null) return plain;
      return [for (final node in nodes) _span(node, colours)];
    } catch (_) {
      // The highlighter does not know this language.
      return plain;
    }
  }

  TextSpan _span(Node node, Palette colours) => TextSpan(
    text: node.value,
    style: _style(node.className, colours),
    children: [
      for (final child in node.children ?? const <Node>[])
        _span(child, colours),
    ],
  );

  TextStyle? _style(String? kind, Palette colours) {
    final colour = switch (kind) {
      'keyword' ||
      'built_in' ||
      'selector-tag' ||
      'tag' ||
      'deletion' => colours.codeKeyword,
      'string' ||
      'regexp' ||
      'addition' ||
      'meta-string' ||
      'template-variable' => colours.codeString,
      'number' || 'literal' || 'symbol' || 'bullet' => colours.codeNumber,
      'title' ||
      'name' ||
      'type' ||
      'attr' ||
      'attribute' ||
      'section' ||
      'selector-class' ||
      'selector-id' => colours.codeName,
      'comment' || 'quote' || 'meta' => colours.faint,
      _ => null,
    };
    return colour == null ? null : TextStyle(color: colour);
  }
}
