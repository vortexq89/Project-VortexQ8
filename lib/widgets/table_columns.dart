import 'dart:math' as math;

import 'package:flutter/rendering.dart';

/// Fits the columns of a table into [available].
///
/// Narrow columns keep the width of their text, and the wide ones share the
/// rest. When there are too many columns for that, each keeps a readable width
/// and the table gets wider than [available], so that it can be scrolled.
class FittedColumns extends IntrinsicColumnWidth {
  /// A column with long text never gets narrower than this.
  static const double readable = 140;

  final double available;

  const FittedColumns(this.available);

  @override
  double minIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      maxIntrinsicWidth(cells, containerWidth);

  @override
  double maxIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) {
    final table = cells.first.parent! as RenderTable;
    final widths = [
      for (var i = 0; i < table.columns; i++) _widthOf(table.column(i)),
    ];
    return math.min(
      _widthOf(cells),
      math.max(widestColumn(widths, available), readable),
    );
  }

  /// Lays the cells out instead of asking them for their width, because
  /// formulas cannot answer that question.
  static double _widthOf(Iterable<RenderBox> cells) {
    var width = 0.0;
    for (final cell in cells) {
      cell.layout(const BoxConstraints(), parentUsesSize: true);
      width = math.max(width, cell.size.width);
    }
    return width;
  }

  /// The largest width that a column may have for all of them to fit.
  static double widestColumn(List<double> widths, double available) {
    final sorted = [...widths]..sort();
    var rest = available;
    for (final (i, width) in sorted.indexed) {
      final share = rest / (sorted.length - i);
      if (width > share) return share;
      rest -= width;
    }
    return double.infinity;
  }
}
