import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:project_vortexq8/models/message_model.dart';
import 'package:project_vortexq8/theme/app_theme.dart';
import 'package:project_vortexq8/widgets/formula.dart';
import 'package:project_vortexq8/widgets/message_view.dart';

/// The formulas in [text], with "block: " in front of those on their own.
List<String> formulasIn(String text) {
  final found = <String>[];
  void visit(md.Node node) {
    if (node is! md.Element) return;
    if (node.tag == 'formula') found.add(node.textContent);
    if (node.tag == 'formula_block') found.add('block: ${node.textContent}');
    node.children?.forEach(visit);
  }

  md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    inlineSyntaxes: [FormulaSyntax()],
    blockSyntaxes: const [FormulaBlockSyntax()],
  ).parse(text).forEach(visit);
  return found;
}

void main() {
  test('finds formulas in a line', () {
    expect(formulasIn(r'Let $B$ and $L$ be costs, so $B + L = 1.10$.'), [
      'B',
      'L',
      'B + L = 1.10',
    ]);
    expect(formulasIn(r'The $n$th and \(a_1 * b_2 * c\) and $$x^2$$ too'), [
      'n',
      'a_1 * b_2 * c',
      'x^2',
    ]);
    expect(formulasIn(r'- a list with $\{x \mid x > 0\}$, also **$y$**'), [
      r'\{x \mid x > 0\}',
      'y',
    ]);
  });

  test('money and names of variables are no formulas', () {
    for (final text in [
      r'It costs $5 today and $6 tomorrow.',
      r'The bat costs $1.00 more than the ball ($0.05).',
      r'Between $5 and $10, or $5-$10.',
      r'Set $HOME/$USER and $PATH in the shell.',
      r'Use `$x$` in code.',
      '```\n\$\$\nx\n\$\$\n```',
      r'Only one $ sign',
    ]) {
      expect(formulasIn(text), isEmpty, reason: text);
    }
  });

  test('finds formulas on lines of their own', () {
    expect(formulasIn('So:\n\$\$\nx = 1\n\$\$\nand\n\\[ y = 2 \\]\n\nend.'), [
      'block: x = 1',
      'block: y = 2',
    ]);
    expect(formulasIn(r'$$x = 1$$'), ['block: x = 1']);
    expect(formulasIn('1. First\n   \$\$x = 1\$\$\n2. Second'), [
      'block: x = 1',
    ]);
    // Part of a sentence, although the line starts with it
    expect(formulasIn(r'$$x$$ is the answer to $$y$$'), ['x', 'y']);
    // The rest is still being written.
    expect(formulasIn('\$\$\nx = 1 +'), isEmpty);
  });

  Future<void> show(WidgetTester tester, String answer) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: SingleChildScrollView(
          child: MessageView(
            message: MessageModel(role: MessageRole.assistant, content: answer),
          ),
        ),
      ),
    ),
  );

  testWidgets('draws formulas that models often write', (tester) async {
    for (final formula in [
      r'x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}',
      r'\sum_{i=1}^{n} i = \frac{n(n+1)}{2} \quad \text{for } n \geq 1',
      r'\int_0^\infty e^{-x^2} \, dx = \dfrac{\sqrt{\pi}}{2}',
      r'\lim_{x \to 0} \frac{\sin x}{x} = 1',
      r'\begin{pmatrix} a & b \\ c & d \end{pmatrix}',
      r'\begin{cases} 1 & \text{if } x > 0 \\ 0 & \text{otherwise} \end{cases}',
      r'\begin{align*} a &= b + c \\ &= d \end{align*}',
      r'\begin{aligned} a &= b \\ c &= d \end{aligned}',
      r'\mathbb{R}, \mathcal{O}(n \log n), \vec{v} \cdot \hat{n}, \nabla f',
      r'A \implies B \iff C, \therefore D, \forall x \in X \; \exists y',
      r'\boxed{42}',
      r'\left( \frac{a}{b} \right)^2 \approx 90^\circ \neq \theta',
      r'\mathbf{F} = m\mathbf{a}, \Delta t \rightarrow 0, 50\%',
      r'\binom{n}{k} \times \overline{AB} \leq \lfloor x \rfloor',
    ]) {
      await show(tester, '\$\$\n$formula\n\$\$\n\nand \$$formula\$ in a line');
      expect(find.text(formula), findsNothing, reason: formula);
      expect(find.byType(Math), findsAtLeastNWidgets(2), reason: formula);
      expect(tester.takeException(), isNull, reason: formula);
    }
  });

  testWidgets('shows the source of a formula it cannot draw', (tester) async {
    await show(tester, r'This is $\nonsense{x}$ here.');
    expect(find.byType(Math), findsNothing);
    expect(
      find.textContaining(r'This is \nonsense{x} here.', findRichText: true),
      findsOneWidget,
    );
  });
}
