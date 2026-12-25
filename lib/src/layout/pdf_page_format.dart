/// The room left empty at each side, in points.
final class PdfInsets {
  const PdfInsets({
    this.left = 0,
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
  });

  const PdfInsets.all(double value)
    : this(left: value, top: value, right: value, bottom: value);

  const PdfInsets.symmetric({double horizontal = 0, double vertical = 0})
    : this(
        left: horizontal,
        top: vertical,
        right: horizontal,
        bottom: vertical,
      );

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get horizontal => left + right;
  double get vertical => top + bottom;
}

/// The size of a page and its margins, in points: 72 to an inch.
final class PdfPageFormat {
  const PdfPageFormat(
    this.width,
    this.height, {
    this.margins = const PdfInsets.all(20 * millimetre),
  });

  /// A millimetre, in points.
  static const double millimetre = 72 / 25.4;

  static const PdfPageFormat a3 = PdfPageFormat(
    297 * millimetre,
    420 * millimetre,
  );
  static const PdfPageFormat a4 = PdfPageFormat(
    210 * millimetre,
    297 * millimetre,
  );
  static const PdfPageFormat a5 = PdfPageFormat(
    148 * millimetre,
    210 * millimetre,
  );
  static const PdfPageFormat letter = PdfPageFormat(612, 792);

  final double width;
  final double height;
  final PdfInsets margins;

  /// The page on its side.
  PdfPageFormat get landscape => PdfPageFormat(height, width, margins: margins);

  PdfPageFormat withMargins(PdfInsets margins) =>
      PdfPageFormat(width, height, margins: margins);

  double get contentWidth => width - margins.horizontal;
  double get contentHeight => height - margins.vertical;
}
