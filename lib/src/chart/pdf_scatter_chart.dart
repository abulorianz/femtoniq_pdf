import 'dart:math';

import '../layout/laid_box.dart';
import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import 'chart_checks.dart';
import 'chart_number.dart';
import 'chart_scale.dart';
import 'chart_sheet.dart';
import 'line_marks.dart';
import 'pdf_chart_look.dart';
import 'pdf_chart_series.dart';

/// Points with a number on both axes, such as the price of each item and how
/// many were sold.
final class PdfScatterChart extends PdfDrawing {
  /// Throws a `PdfAmountException` for a value that is no number.
  PdfScatterChart({
    required this.series,
    this.title,
    this.acrossTitle,
    this.upTitle,
    this.height = 220,
    this.look = const PdfChartLook(),
  }) : _numbers = <List<(ChartNumber, ChartNumber)>>[
         for (final one in series)
           <(ChartNumber, ChartNumber)>[
             for (final (across, up) in one.points)
               (ChartNumber(across), ChartNumber(up)),
           ],
       ] {
    checkHeight(height);
  }

  final List<PdfChartPoints> series;
  final String? title;

  /// What the numbers below and beside the chart are.
  final String? acrossTitle;
  final String? upTitle;

  /// Of all of it, with the title and the legend.
  final double height;
  final PdfChartLook look;
  final List<List<(ChartNumber, ChartNumber)>> _numbers;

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
        (name: one.name, color: colors[i], isLine: false),
    ]);
    final points = _numbers.expand((all) => all).toList();
    final acrossScale = _scaleOf(
      points.map((point) => point.$1),
      max(2, width ~/ 80),
    );
    final upScale = _scaleOf(
      points.map((point) => point.$2),
      max(2, height ~/ 40),
    );
    final upMarks = <(double, ChartLabel)>[
      for (final (:value, :text) in upScale.marks) (value, sheet.label(text)),
    ];
    final acrossMarks = <(double, ChartLabel)>[
      for (final (:value, :text) in acrossScale.marks)
        (value, sheet.label(text)),
    ];
    final line = upMarks.first.$2.box.height;
    final isRight = sheet.isRightToLeft;

    if (upTitle case final text?) {
      final label = sheet.label(text);
      sheet
        ..put(label, isRight ? width - label.width : 0, sheet.used)
        ..used += label.box.height + 2;
    }
    var bottom = height - line - 4;
    if (acrossTitle case final text?) {
      final label = sheet.label(text);
      bottom -= label.box.height + 2;
      sheet.put(
        label,
        isRight ? 0 : width - label.width,
        height - label.box.height,
      );
    }
    final beside = upMarks.map((mark) => mark.$2.width).reduce(max) + 5;
    final end = acrossMarks.last.$2.width / 2;
    final left = isRight ? end : beside;
    final right = width - (isRight ? beside : end);
    final top = sheet.used + line / 2;
    if (bottom - top < 20 || right - left < 20) {
      throw ArgumentError.value(height, 'height', 'leaves no room');
    }

    double xOf(double value) {
      final part =
          (value - acrossScale.start) / (acrossScale.end - acrossScale.start);
      return isRight
          ? right - part * (right - left)
          : left + part * (right - left);
    }

    double yOf(double value) =>
        bottom -
        (value - upScale.start) /
            (upScale.end - upScale.start) *
            (bottom - top);

    for (final (value, label) in upMarks) {
      final y = yOf(value);
      if (look.gridLine case final grid?) {
        sheet.line(left, y, right, y, grid);
      }
      sheet.put(
        label,
        isRight ? right + 5 : left - 5 - label.width,
        y - label.box.height / 2,
      );
    }
    final gap = (xOf(acrossMarks[1].$1) - xOf(acrossMarks[0].$1)).abs();
    final widest = acrossMarks.map((mark) => mark.$2.width).reduce(max);
    final step = max(1, ((widest + 6) / gap).ceil());
    for (final (i, (value, label)) in acrossMarks.indexed) {
      final x = xOf(value);
      if (look.gridLine case final grid?) sheet.line(x, top, x, bottom, grid);
      if (i % step == 0) sheet.put(label, x - label.width / 2, bottom + 4);
    }
    sheet
      ..line(left, bottom, right, bottom, look.axisLine)
      ..line(
        isRight ? right : left,
        top,
        isRight ? right : left,
        bottom,
        look.axisLine,
      );
    for (final (s, all) in _numbers.indexed) {
      for (final (across, up) in all) {
        sheet.dot(xOf(across.value), yOf(up.value), colors[s], radius: 2.8);
      }
    }
    return sheet.finish(height);
  }

  static ChartScale _scaleOf(Iterable<ChartNumber> numbers, int steps) {
    final (least, most) = rangeOf(
      numbers.map((number) => number.value),
      hasZero: false,
    );
    // Zero is on the axis when it is not far.
    final start = least > 0 && least < most / 2 ? 0.0 : least;
    return ChartScale(
      start,
      most,
      steps: steps,
      isWhole: numbers.every((number) => number.isWhole),
    );
  }
}
