import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../theme/app_theme.dart';
import 'code_block.dart';
import 'common.dart';
import 'formula.dart';
import 'table_columns.dart';

/// Shows Markdown with code, tables and formulas, as models write it.
class FormattedText extends StatelessWidget {
  final String text;

  /// Makes it smaller and lighter, for what is less important.
  final bool isFaint;

  const FormattedText(this.text, {super.key, this.isFaint = false});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) => _build(context, space.maxWidth),
  );

  Widget _build(BuildContext context, double width) {
    final colours = context.c;
    final body = TextStyle(
      fontFamily: AppFonts.body,
      fontSize: isFaint ? 13.5 : 15.5,
      height: 1.6,
      color: isFaint ? colours.muted : colours.text,
    );
    TextStyle heading(double size) => TextStyle(
      fontFamily: AppFonts.display,
      fontSize: isFaint ? 14.5 : size,
      height: 1.3,
      fontWeight: FontWeight.w600,
      color: body.color,
    );
    return MarkdownBody(
      data: text,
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
        blockSpacing: isFaint ? 9 : 14,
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
          fontSize: isFaint ? 12.5 : 13.5,
          color: body.color,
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
