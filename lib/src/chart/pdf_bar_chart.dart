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

/// How the bars of several series stand.
enum PdfBarGrouping {
  /// Beside each other.
  grouped,

  /// On each other: the whole bar is the sum.
  stacked,

  /// On each other, each as its share of 100%.
  shares,
}

/// Bars for each label, such as the sales of each month.
///
/// ```dart
/// PdfBarChart(
///   title: 'المبيعات',
///   labels: ['كانون الثاني', 'شباط'],
///   series: [PdfChartSeries('بغداد', ['1250000', '980000'])],
/// )
/// ```
///
/// Bars always start at zero, as their length is what is compared.
final class PdfBarChart extends PdfDrawing {
  /// Throws a `PdfAmountException` for a value that is no number.
  PdfBarChart({
    required this.labels,
    required this.series,
    this.lines = const <PdfChartSeries>[],
    this.title,
    this.grouping = PdfBarGrouping.grouped,
    this.isHorizontal = false,
    this.height = 200,
    this.look = const PdfChartLook(),
  }) : _numbers = numbersOf(series, labels),
       _lineNumbers = numbersOf(lines, labels) {
    checkHeight(height);
    if (grouping == PdfBarGrouping.shares) {
      _numbers.forEach(checkNoneBelowZero);
      if (lines.isNotEmpty) {
        throw ArgumentError.value(
          lines.length,
          'lines',
          'have no place on an axis of shares',
        );
      }
    }
    if (isHorizontal && lines.isNotEmpty) {
      throw ArgumentError.value(
        lines.length,
        'lines',
        'go over upright bars only',
      );
    }
  }

  /// When there is no room for all, only some are written. For long names, take
  /// [isHorizontal].
  final List<String> labels;
  final List<PdfChartSeries> series;

  /// Drawn as lines over the bars, on the same axis, such as the target of each
  /// month.
  final List<PdfChartSeries> lines;
  final String? title;
  final PdfBarGrouping grouping;

  /// Whether the bars go across, one below the other.
  final bool isHorizontal;

  /// Of all of it, with the title and the legend.
  final double height;
  final PdfChartLook look;
  final List<List<ChartNumber?>> _numbers;
  final List<List<ChartNumber?>> _lineNumbers;

  bool get _isStacked => grouping != PdfBarGrouping.grouped;

  /// Wider bars look heavy.
  static const double _widest = 26;

  @override
  double naturalWidth(DrawingTools tools) => 240;

  @override
  LaidDrawing layIn(double width, DrawingTools tools) {
    final sheet = ChartSheet(tools, look, width)..addTitle(title);
    final colors = sheet.colorsOf(<PdfColor?>[
      for (final one in <PdfChartSeries>[...series, ...lines]) one.color,
    ]);
    sheet.addLegend(<LegendEntry>[
      for (final (i, one) in <PdfChartSeries>[...series, ...lines].indexed)
        (name: one.name, color: colors[i], isLine: i >= series.length),
    ]);
    final isShares = grouping == PdfBarGrouping.shares;
    final plot = ChartPlot(
      sheet,
      height,
      labels,
      isShares ? const ChartScale.percents() : _scale(),
      showsValues: !isShares && look.values != PdfChartValues.never,
      isHorizontal: isHorizontal,
      marksEnd: isShares ? '%' : '',
    );
    _isStacked
        ? _drawStacks(sheet, plot, colors)
        : _drawGroups(sheet, plot, colors);
    plot.drawAxis();
    drawLines(sheet, plot, <ChartLine>[
      for (final (i, numbers) in _lineNumbers.indexed)
        (
          color: colors[series.length + i],
          values: <double?>[for (final number in numbers) number?.value],
        ),
    ], showsPoints: haveRoomForPoints(plot));
    return sheet.finish(height);
  }

  ChartScale _scale() {
    final values = <double?>[
      for (final numbers in _lineNumbers)
        for (final number in numbers) number?.value,
      if (_isStacked)
        for (var i = 0; i < labels.length; i++) ...<double>[
          _sumAt(i, isBelow: false),
          _sumAt(i, isBelow: true),
        ]
      else
        for (final numbers in _numbers)
          for (final number in numbers) number?.value,
    ];
    final (least, most) = rangeOf(values, hasZero: true);
    return ChartScale(
      least,
      most,
      steps: isHorizontal ? 5 : max(2, height ~/ 40),
      isWhole: <List<ChartNumber?>>[
        ..._numbers,
        ..._lineNumbers,
      ].every((all) => all.every((one) => one?.isWhole ?? true)),
    );
  }

  double _sumAt(int i, {required bool isBelow}) => _numbers.fold(0, (sum, all) {
    final value = all[i]?.value ?? 0;
    return value < 0 == isBelow ? sum + value : sum;
  });

  /// How wide a bar is, when [count] stand beside each other.
  double _thickness(ChartPlot plot, int count) =>
      min(_widest, plot.slot * 0.72 / max(1, count));

  void _fill(
    ChartSheet sheet,
    ({double x, double y, double width, double height}) box,
    PdfColor color,
  ) => sheet.draw(
    DrawnShape()..addBox(box.x, box.y, box.width, box.height),
    ShapeLook(fill: color.rgb),
  );

  void _drawGroups(ChartSheet sheet, ChartPlot plot, List<PdfColor> colors) {
    final thick = _thickness(plot, series.length);
    // A little room between neighbours.
    final gap = series.length > 1 ? min(1.0, thick * 0.1) : 0.0;
    final labels = <ValueLabel>[];
    for (final (s, numbers) in _numbers.indexed) {
      for (final (i, number) in numbers.indexed) {
        if (number == null) continue;
        final far = (s - series.length / 2) * thick / plot.slot + 0.5;
        final box = plot.boxOf(
          plot.along(i, far + gap / 2 / plot.slot),
          plot.along(i, far + (thick - gap / 2) / plot.slot),
          plot.placeOf(0),
          plot.placeOf(number.value),
        );
        _fill(sheet, box, colors[s]);
        // Lines go over what is above the bars.
        if (lines.isEmpty) {
          labels.add(_beyond(sheet, box, number));
        } else {
          _putInside(sheet, box, number, colors[s]);
        }
      }
    }
    plot.addValues(labels);
  }

  /// The label of a bar at its foot, where there is room for it.
  void _putInside(
    ChartSheet sheet,
    ({double x, double y, double width, double height}) box,
    ChartNumber number,
    PdfColor color,
  ) {
    if (look.values == PdfChartValues.never) return;
    final label = sheet.label(number.text, color: ChartSheet.inkOn(color));
    final fits =
        label.width + 3 <= box.width && label.box.height + 2 <= box.height;
    if (!fits && look.values != PdfChartValues.always) return;
    sheet.put(
      label,
      box.x + (box.width - label.width) / 2,
      number.value < 0 ? box.y + 1 : box.y + box.height - label.box.height - 1,
    );
  }

  /// The label of a whole bar, at its end.
  ValueLabel _beyond(
    ChartSheet sheet,
    ({double x, double y, double width, double height}) box,
    ChartNumber number,
  ) {
    final label = sheet.label(number.text);
    final isBelow = number.value < 0;
    if (!isHorizontal) {
      return (
        label: label,
        x: box.x + (box.width - label.width) / 2,
        y: isBelow ? box.y + box.height + 1 : box.y - label.box.height - 1,
      );
    }
    return (
      label: label,
      x: isBelow == sheet.isRightToLeft
          ? box.x + box.width + 4
          : box.x - label.width - 4,
      y: box.y + (box.height - label.box.height) / 2,
    );
  }

  void _drawStacks(ChartSheet sheet, ChartPlot plot, List<PdfColor> colors) {
    final thick = _thickness(plot, 1);
    final start = 0.5 - thick / 2 / plot.slot;
    for (var i = 0; i < labels.length; i++) {
      final numbers = <ChartNumber?>[for (final all in _numbers) all[i]];
      final isShares = grouping == PdfBarGrouping.shares;
      final percents = isShares ? percentsOf(numbers) : const <int>[];
      final whole = _sumAt(i, isBelow: false);
      var (up, down) = (0.0, 0.0);
      for (final (s, number) in numbers.indexed) {
        if (number == null || number.value == 0) continue;
        final size = isShares ? number.value / whole * 100 : number.value;
        final from = size < 0 ? down : up;
        size < 0 ? down += size : up += size;
        final whole0 = plot.boxOf(
          plot.along(i, start),
          plot.along(i, start + thick / plot.slot),
          plot.placeOf(from),
          plot.placeOf(from + size),
        );
        final box = _withGap(whole0);
        _fill(sheet, box, colors[s]);
        if (look.values == PdfChartValues.never) continue;
        final label = sheet.label(
          isShares ? percentText(percents[s]) : number.text,
          color: ChartSheet.inkOn(colors[s]),
        );
        final fits =
            label.width + 3 <= box.width && label.box.height <= box.height + 1;
        if (!fits && look.values != PdfChartValues.always) continue;
        sheet.put(
          label,
          box.x + (box.width - label.width) / 2,
          box.y + (box.height - label.box.height) / 2,
        );
      }
    }
  }

  /// A thin white line between the parts of a stack.
  ({double x, double y, double width, double height}) _withGap(
    ({double x, double y, double width, double height}) box,
  ) {
    final (:x, :y, :width, :height) = box;
    if (isHorizontal) {
      final gap = min(0.8, width / 4);
      return (x: x + gap / 2, y: y, width: width - gap, height: height);
    }
    final gap = min(0.8, height / 4);
    return (x: x, y: y + gap / 2, width: width, height: height - gap);
  }
}
