import '../layout/pdf_color.dart';

/// Values that belong together, such as the sales of a branch: one for each
/// label of the chart.
final class PdfChartSeries {
  const PdfChartSeries(this.name, this.values, {this.color});

  /// For the legend. It is not shown for a chart with one series.
  final String name;

  /// Exact texts such as `1250000` or `-99.50`, never a `double`. `null` where
  /// there is none, which is not the same as `0`.
  final List<String?> values;

  /// Without one, the next of the look.
  final PdfColor? color;
}

/// A part of a [name] in a whole, such as the share of a branch.
final class PdfChartSlice {
  const PdfChartSlice(this.name, this.value, {this.color});

  final String name;

  /// An exact text such as `1250000`, not below zero.
  final String value;

  /// Without one, the next of the look.
  final PdfColor? color;
}

/// Points at places of their own on both axes.
final class PdfChartPoints {
  const PdfChartPoints(this.name, this.points, {this.color});

  final String name;

  /// Exact texts: how far across, and how far up.
  final List<(String across, String up)> points;

  /// Without one, the next of the look.
  final PdfColor? color;
}
