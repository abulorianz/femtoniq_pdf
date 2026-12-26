import 'dart:math';

import '../layout/laid_box.dart';
import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../write/drawn_shape.dart';
import 'chart_checks.dart';
import 'chart_number.dart';
import 'chart_sheet.dart';
import 'pdf_chart_look.dart';
import 'pdf_chart_series.dart';

/// The parts of a whole, such as the share of each branch in the sales.
///
/// The legend has the name of each part, its value and its share. The shares are
/// 100% together.
///
/// Parts of nearly the same size are hard to compare here: take bars for them.
final class PdfPieChart extends PdfDrawing {
  /// Throws a `PdfAmountException` for a value that is no number.
  PdfPieChart({
    required this.slices,
    this.title,
    this.hole = 0,
    this.height = 160,
    this.look = const PdfChartLook(),
  }) : _numbers = <ChartNumber>[
         for (final slice in slices) ChartNumber(slice.value),
       ] {
    checkHeight(height);
    checkNoneBelowZero(_numbers);
    if (!(hole >= 0 && hole < 1)) {
      throw ArgumentError.value(hole, 'hole', 'must be from 0 to below 1');
    }
    if (_numbers.every((number) => number.value == 0)) {
      throw ArgumentError.value(slices.length, 'slices', 'have no whole');
    }
  }

  /// In this order, from the top on to the right.
  final List<PdfChartSlice> slices;
  final String? title;

  /// How much of the circle is empty in its middle, such as 0.6 for a ring.
  final double hole;

  /// Of all of it, with the title and the legend.
  final double height;
  final PdfChartLook look;
  final List<ChartNumber> _numbers;

  static const double _between = 18;

  @override
  double naturalWidth(DrawingTools tools) => 240;

  @override
  LaidDrawing layIn(double width, DrawingTools tools) {
    final sheet = ChartSheet(tools, look, width)..addTitle(title);
    final colors = sheet.colorsOf(<PdfColor?>[
      for (final slice in slices) slice.color,
    ]);
    final percents = percentsOf(_numbers);
    String shareOf(int i) =>
        _numbers[i].value == 0 ? '0%' : percentText(percents[i]);
    final entries = <LegendEntry>[
      for (final (i, slice) in slices.indexed)
        (
          // The marks keep the number and its share together.
          name: look.values == PdfChartValues.never
              ? slice.name
              : '${slice.name}  \u2066${_numbers[i].text}\u2069'
                    '  \u2066${shareOf(i)}\u2069',
          color: colors[i],
          isLine: false,
        ),
    ];
    final hasLegend = look.showsLegend ?? true;
    var room = height - sheet.used;
    var circle = (x: width / 2, room: width);
    if (hasLegend) {
      final wanted = min(sheet.legendWidth(entries) + 0.02, width * 0.6);
      final side = min(room, width - wanted - _between);
      final beside = sheet.legendColumn(entries, 0, 0, wanted, draws: false);
      if (side >= min(room, width) * 0.6 && beside <= room) {
        // Both are in the middle together.
        final start = (width - side - _between - wanted) / 2;
        final isRight = sheet.isRightToLeft;
        circle = (
          x: isRight ? width - start - side / 2 : start + side / 2,
          room: side,
        );
        sheet.legendColumn(
          entries,
          isRight ? start : start + side + _between,
          sheet.used + (room - beside) / 2,
          wanted,
        );
      } else {
        final below = sheet.legendColumn(entries, 0, 0, width, draws: false);
        sheet.legendColumn(entries, 0, height - below, width);
        room -= below + 8;
      }
    }
    final radius = min(room, circle.room) / 2 - 1;
    if (radius < 10) {
      throw ArgumentError.value(height, 'height', 'leaves no room');
    }
    _drawSlices(
      sheet,
      circle.x,
      sheet.used + room / 2,
      radius,
      colors,
      shareOf,
    );
    return sheet.finish(height);
  }

  void _drawSlices(
    ChartSheet sheet,
    double x,
    double y,
    double radius,
    List<PdfColor> colors,
    String Function(int) shareOf,
  ) {
    final whole = _numbers.fold(0.0, (sum, number) => sum + number.value);
    final isOne = _numbers.where((number) => number.value > 0).length == 1;
    var turn = 0.0;
    for (final (i, number) in _numbers.indexed) {
      if (number.value == 0) continue;
      final part = number.value / whole;
      sheet.draw(
        _sliceOf(x, y, radius, turn, part),
        ShapeLook(
          fill: colors[i].rgb,
          line: isOne ? null : PdfColor.white.rgb,
          lineWidth: 1.2,
        ),
      );
      if (look.values != PdfChartValues.never) {
        final label = sheet.label(
          shareOf(i),
          color: ChartSheet.inkOn(colors[i]),
        );
        final middle = (turn + part / 2) * 2 * pi;
        final far = isOne && hole == 0
            ? 0.0
            : radius * (hole == 0 ? 0.68 : (1 + hole) / 2);
        // How wide the slice is there, and how deep.
        final across = part >= 0.5 ? radius : 2 * far * sin(part * pi);
        final fits =
            max(label.width, label.box.height) + 4 <= across &&
            label.width + 2 <= radius * (1 - hole);
        if (fits || look.values == PdfChartValues.always) {
          sheet.put(
            label,
            x + far * sin(middle) - label.width / 2,
            y - far * cos(middle) - label.box.height / 2,
          );
        }
      }
      turn += part;
    }
  }

  /// A slice that starts at [turn], both counted in whole turns from the top to
  /// the right.
  DrawnShape _sliceOf(
    double x,
    double y,
    double radius,
    double turn,
    double part,
  ) {
    final shape = DrawnShape();
    final (from, to) = (turn * 2 * pi, (turn + part) * 2 * pi);
    final inner = radius * hole;
    shape.moveTo(x + radius * sin(from), y - radius * cos(from));
    _addArc(shape, x, y, radius, from, to);
    if (inner > 0) {
      shape.lineTo(x + inner * sin(to), y - inner * cos(to));
      _addArc(shape, x, y, inner, to, from);
    } else if (part < 1) {
      shape.lineTo(x, y);
    }
    shape.close();
    return shape;
  }

  /// Curves along a circle, each no longer than a quarter of it.
  static void _addArc(
    DrawnShape shape,
    double x,
    double y,
    double radius,
    double from,
    double to,
  ) {
    final count = max(1, ((to - from).abs() / (pi / 2) - 1e-9).ceil());
    final step = (to - from) / count;
    final reach = 4 / 3 * tan(step / 4) * radius;
    for (var i = 0; i < count; i++) {
      final (a, b) = (from + step * i, from + step * (i + 1));
      shape.curveTo(
        x + radius * sin(a) + reach * cos(a),
        y - radius * cos(a) + reach * sin(a),
        x + radius * sin(b) - reach * cos(b),
        y - radius * cos(b) - reach * sin(b),
        x + radius * sin(b),
        y - radius * cos(b),
      );
    }
  }
}
