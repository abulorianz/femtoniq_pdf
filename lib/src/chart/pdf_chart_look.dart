import '../layout/pdf_color.dart';
import '../layout/pdf_text_style.dart';

/// Whether the values are written on a chart.
enum PdfChartValues {
  /// Where there is room for them. A chart of 6 months has them, and one of 31
  /// days has only its axis.
  automatic,

  /// On all, even when they cover each other.
  always,
  never,
}

/// The colours, lines and texts of a chart. Change one with [copyWith].
final class PdfChartLook {
  const PdfChartLook({
    this.colors = defaultColors,
    this.style,
    this.titleStyle,
    this.values = PdfChartValues.automatic,
    this.showsLegend,
    this.gridLine = const PdfLineStyle(color: PdfColor(0xE3E6E4)),
    this.axisLine = const PdfLineStyle(color: PdfColor(0x8C948F), width: 0.75),
    this.direction = PdfTextDirection.automatic,
  });

  /// Green first. Each can be told from the one after it, also by people who do
  /// not see all colours.
  static const List<PdfColor> defaultColors = <PdfColor>[
    PdfColor(0x1F6B35),
    PdfColor(0xDB7D22),
    PdfColor(0x2F6DB5),
    PdfColor(0xC2417C),
    PdfColor(0x8A8F2A),
    PdfColor(0x7A55C7),
    PdfColor(0x17A3A0),
    PdfColor(0xB8493A),
  ];

  /// For the series that have none of their own, one after the other. They are
  /// not used twice: a chart with more series needs more colours.
  final List<PdfColor> colors;

  /// Of the texts. Without one, that of the document, a little smaller.
  final PdfTextStyle? style;

  /// Of the title. Without one, that of the document.
  final PdfTextStyle? titleStyle;
  final PdfChartValues values;

  /// Without a word, a chart with more than one series has one.
  final bool? showsLegend;

  /// Behind the chart, one at each number of the axis. `null` for none.
  final PdfLineStyle? gridLine;

  /// Where the values are zero.
  final PdfLineStyle axisLine;

  /// The side the first label stands at. Without one, that of the document.
  final PdfTextDirection direction;

  PdfChartLook copyWith({
    List<PdfColor>? colors,
    PdfTextStyle? style,
    PdfTextStyle? titleStyle,
    PdfChartValues? values,
    bool? showsLegend,
    PdfLineStyle? gridLine,
    PdfLineStyle? axisLine,
    PdfTextDirection? direction,
  }) => PdfChartLook(
    colors: colors ?? this.colors,
    style: style ?? this.style,
    titleStyle: titleStyle ?? this.titleStyle,
    values: values ?? this.values,
    showsLegend: showsLegend ?? this.showsLegend,
    gridLine: gridLine ?? this.gridLine,
    axisLine: axisLine ?? this.axisLine,
    direction: direction ?? this.direction,
  );
}
