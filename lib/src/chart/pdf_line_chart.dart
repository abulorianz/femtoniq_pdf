import 'dart:math';

import '../layout/laid_box.dart';
import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../write/drawn_shape.dart';
import 'chart_checks.dart';
import 'chart_number.dart';
import 'chart_plot.dart';
import 'chart_scale.dart';
import 'chart_sheet.dart';
import 'line_marks.dart';
import 'pdf_chart_look.dart';
import 'pdf_chart_series.dart';

/// What is below the lines of a chart.
enum PdfLineArea {
  /// Nothing.
  none,

  /// A pale ground from each line down to zero.
  filled,

  /// Each on the one before it: the line at the top is the sum.
  stacked,
}

/// A line for each series, such as the profit over a year.
///
/// A line is broken where a value is `null`.
final class PdfLineChart extends PdfDrawing {
  /// Throws a `PdfAmountException` for a value that is no number.
  PdfLineChart({
    required this.labels,
    required this.series,
    this.title,
    this.area = PdfLineArea.none,
    this.startsAtZero = true,
    this.height = 200,
    this.look = const PdfChartLook(),
  }) : _numbers = numbersOf(series, labels) {
    checkHeight(height);
    if (area == PdfLineArea.stacked) _numbers.forEach(checkNoneBelowZero);
  }

  /// When there is no room for all, only some are written.
  final List<String> labels;
  final List<PdfChartSeries> series;
  final String? title;
  final PdfLineArea area;

  /// Whether zero is on the axis. Without it small changes look large, so say so
  /// in the [title]. An [area] always has it.
  final bool startsAtZero;

  /// Of all of it, with the title and the legend.
  final double height;
  final PdfChartLook look;
  final List<List<ChartNumber?>> _numbers;

  @override
  double naturalWidth(DrawingTools tools) => 240;

  @override
  LaidDrawing layIn(double width, DrawingTools tools) {
    final sheet = ChartSheet(tools, look, width)..addTitle(title);
    final colors = sheet.colorsOf(<PdfColor?>[
      for (final one in series) one.color,
    ]);
    sheet.addLegend(<LegendEntry>[
      for (final (i, one) in series.indexed)
        (name: one.name, color: colors[i], isLine: area == PdfLineArea.none),
    ]);
    final isStacked = area == PdfLineArea.stacked;
    final values = <List<double?>>[
      for (final numbers in _numbers)
        <double?>[for (final number in numbers) number?.value],
    ];
    if (isStacked) {
      for (var s = 0; s < values.length; s++) {
        for (var i = 0; i < labels.length; i++) {
          values[s][i] = (values[s][i] ?? 0) + (s == 0 ? 0 : values[s - 1][i]!);
        }
      }
    }
    final (least, most) = rangeOf(
      values.expand((all) => all),
      hasZero: startsAtZero || area != PdfLineArea.none,
    );
    final plot = ChartPlot(
      sheet,
      height,
      labels,
      ChartScale(
        least,
        most,
        steps: max(2, height ~/ 40),
        isWhole: _numbers.every(
          (all) => all.every((number) => number?.isWhole ?? true),
        ),
      ),
      showsValues: look.values != PdfChartValues.never,
    );
    // The ones behind first.
    for (var s = values.length - 1; s >= 0; s--) {
      if (area == PdfLineArea.none) break;
      _fillBelow(
        sheet,
        plot,
        values[s],
        isStacked && s > 0 ? values[s - 1] : null,
        ShapeLook(fill: colors[s].rgb, opacity: isStacked ? 0.75 : 0.18),
      );
    }
    plot.drawAxis();
    drawLines(sheet, plot, <ChartLine>[
      for (final (s, all) in values.indexed) (color: colors[s], values: all),
    ], showsPoints: !isStacked && haveRoomForPoints(plot));
    if (!isStacked) {
      plot.addValues(<ValueLabel>[
        for (final (s, numbers) in _numbers.indexed)
          for (final (i, number) in numbers.indexed)
            if (number != null) _above(sheet, plot, i, number, values, s),
      ]);
    }
    return sheet.finish(height);
  }

  /// Above a point, or below it when another line is close above.
  static ValueLabel _above(
    ChartSheet sheet,
    ChartPlot plot,
    int i,
    ChartNumber number,
    List<List<double?>> values,
    int series,
  ) {
    final label = sheet.label(number.text);
    final y = plot.placeOf(number.value);
    final own = values[series];
    // In the bend of a line there is more room below.
    final isBend =
        i > 0 &&
        i + 1 < own.length &&
        (own[i - 1] ?? number.value) > number.value &&
        (own[i + 1] ?? number.value) > number.value;
    final isLowest = values.length == 1
        ? isBend
        : values.indexed.every(
            (entry) =>
                entry.$1 == series ||
                entry.$2[i] == null ||
                entry.$2[i]! > number.value,
          );
    return (
      label: label,
      x: plot.along(i) - label.width / 2,
      y: isLowest ? y + 3 : y - label.box.height - 3,
    );
  }

  static void _fillBelow(
    ChartSheet sheet,
    ChartPlot plot,
    List<double?> values,
    List<double?>? below,
    ShapeLook look,
  ) {
    final shape = DrawnShape();
    for (var i = 0; i < values.length;) {
      if (values[i] == null) {
        i++;
        continue;
      }
      final first = i;
      while (i < values.length && values[i] != null) {
        i++;
      }
      double groundOf(int at) => plot.placeOf(below?[at] ?? 0);
      shape.moveTo(plot.along(first), plot.placeOf(values[first]!));
      for (var at = first + 1; at < i; at++) {
        shape.lineTo(plot.along(at), plot.placeOf(values[at]!));
      }
      for (var at = i - 1; at >= first; at--) {
        shape.lineTo(plot.along(at), groundOf(at));
      }
      shape.close();
    }
    sheet.draw(shape, look);
  }
}
