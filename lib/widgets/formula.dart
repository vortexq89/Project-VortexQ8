import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;

/// Finds formulas inside a line: `$…$`, `$$…$$`, `\(…\)` and `\[…\]`.
///
/// A dollar sign is also money. So a formula in single dollar signs may not
/// start or end with a space, and no letter or digit may follow it, except in
/// words such as "the $n$th".
class FormulaSyntax extends md.InlineSyntax {
  FormulaSyntax()
    : super(
        r'\$\$([^$]+)\$\$'
        r'|\$(?!\s)((?:\\.|[^\\$\n])+)(?<!\s)\$(?!(?!(?:th|st|nd|rd|s)\b)\w)'
        r'|\\\(([\s\S]+?)\\\)'
        r'|\\\[([\s\S]+?)\\\]',
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final formula = match[1] ?? match[2] ?? match[3] ?? match[4]!;
    parser.addNode(md.Element.text('formula', formula.trim()));
    return true;
  }
}

/// Finds formulas that stand on lines of their own.
class FormulaBlockSyntax extends md.BlockSyntax {
  const FormulaBlockSyntax();

  @override
  RegExp get pattern => RegExp(r'^ {0,3}(\$\$|\\\[)');

  /// The formula that starts at the current line and the number of its lines,
  /// or null while its end is not there yet.
  (String, int)? _formula(md.BlockParser parser) {
    final start = pattern.firstMatch(parser.current.content);
    if (start == null) return null;
    final end = start[1] == r'$$' ? r'$$' : r'\]';
    var text = parser.current.content.substring(start.end);
    for (var lines = 1; ; lines++) {
      final length = text.indexOf(end);
      if (length >= 0) {
        // With more text after it, the formula is part of a sentence.
        final isAlone = text.substring(length + end.length).trim().isEmpty;
        return isAlone ? (text.substring(0, length).trim(), lines) : null;
      }
      final next = parser.peek(lines);
      if (next == null) return null;
      text += '\n${next.content}';
    }
  }

  @override
  bool canParse(md.BlockParser parser) => _formula(parser) != null;

  @override
  md.Node parse(md.BlockParser parser) {
    final (formula, lines) = _formula(parser)!;
    for (var i = 0; i < lines; i++) {
      parser.advance();
    }
    return md.Element.text('formula_block', formula);
  }
}

/// Draws the formulas that the two syntaxes find.
class FormulaBuilder extends MarkdownElementBuilder {
  final bool isBlock;
  final TextStyle style;

  FormulaBuilder({required this.style, this.isBlock = false});

  @override
  bool isBlockElement() => isBlock;

  @override
  Widget visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final source = element.textContent;
    final textStyle = isBlock ? style : style.merge(parentStyle);
    final formula = Math.tex(
      _withKnownNames(source),
      mathStyle: isBlock ? MathStyle.display : MathStyle.text,
      textStyle: textStyle.copyWith(
        // The letters of formulas are smaller than those of the text.
        fontSize: (textStyle.fontSize ?? 15) * 1.15,
      ),
      // A line already enlarges what stands in it.
      textScaleFactor: isBlock ? null : 1,
    );
    if (formula.parseError != null) {
      return Text.rich(TextSpan(text: source, style: textStyle));
    }
    if (isBlock) {
      return Semantics(
        label: source,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: formula,
        ),
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          for (final part in source.length > 40 ? _parts(formula) : [formula])
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: FittedBox(fit: BoxFit.scaleDown, child: part),
            ),
        ],
      ),
    );
  }

  /// Splits a long formula after signs such as = and +, so that it can go on
  /// in the next line.
  static List<Widget> _parts(Math formula) {
    const afterRelation = 500;
    final split = formula.texBreak(relPenalty: afterRelation);
    return [
      for (final (i, part) in split.parts.indexed)
        Padding(
          // The space after an = gets lost where a part ends.
          padding: EdgeInsets.only(
            right: split.penalties[i] == afterRelation ? 5 : 0,
          ),
          child: part,
        ),
    ];
  }

  /// Environments that the renderer has under another name.
  static String _withKnownNames(String formula) => formula.replaceAllMapped(
    RegExp(r'\\(begin|end)\{(?:align|equation|gather|gathered|split)\*?\}'),
    (match) => '\\${match[1]}{aligned}',
  );
}
