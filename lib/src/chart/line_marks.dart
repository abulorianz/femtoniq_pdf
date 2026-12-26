import 'dart:math';

import '../write/drawn_shape.dart';
import 'chart_plot.dart';
import 'chart_sheet.dart';

/// Draws lines over a chart, broken where there is no value.
void drawLines(
  ChartSheet sheet,
  ChartPlot plot,
  List<ChartLine> lines, {
  required bool showsPoints,
}) {
  for (final (:color, :values) in lines) {
    final shape = DrawnShape();
    var isOpen = false;
    for (final (i, value) in values.indexed) {
      if (value == null) {
        isOpen = false;
        continue;
      }
      final (x, y) = (plot.along(i), plot.placeOf(value));
      isOpen ? shape.lineTo(x, y) : shape.moveTo(x, y);
      isOpen = true;
    }
    sheet.draw(shape, ShapeLook(line: color.rgb, lineWidth: 1.6));
  }
  for (final (:color, :values) in lines) {
    for (final (i, value) in values.indexed) {
      if (value == null) continue;
      // One with none beside it has no line, and is seen by its dot alone.
      final isAlone =
          (i == 0 || values[i - 1] == null) &&
          (i + 1 == values.length || values[i + 1] == null);
      if (showsPoints || isAlone) {
        sheet.dot(plot.along(i), plot.placeOf(value), color);
      }
    }
  }
}

/// Whether there is room for a dot on each point.
bool haveRoomForPoints(ChartPlot plot) => plot.slot >= 9;

/// The least and the most of [values], with zero among them when [hasZero].
(double, double) rangeOf(Iterable<double?> values, {required bool hasZero}) {
  final all = <double>[...values.nonNulls, if (hasZero) 0];
  if (all.isEmpty) return (0, 0);
  return (all.reduce(min), all.reduce(max));
}
