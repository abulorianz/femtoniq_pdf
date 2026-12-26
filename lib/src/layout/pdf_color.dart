/// A colour of the screen: red, green and blue.
final class PdfColor {
  /// [rgb] is written as on the web: `PdfColor(0x1F4E79)`.
  const PdfColor(int rgb) : rgb = rgb & 0xFFFFFF;

  static const PdfColor black = PdfColor(0x000000);
  static const PdfColor white = PdfColor(0xFFFFFF);

  final int rgb;

  @override
  bool operator ==(Object other) => other is PdfColor && other.rgb == rgb;

  @override
  int get hashCode => rgb.hashCode;
}

/// How a line is drawn. [width] is in points.
final class PdfLineStyle {
  const PdfLineStyle({this.color = PdfColor.black, this.width = 0.5});

  final PdfColor color;
  final double width;
}

/// The lines around a box. A side without one has none.
final class PdfBorder {
  const PdfBorder({this.left, this.top, this.right, this.bottom});

  const PdfBorder.all(PdfLineStyle line)
    : this(left: line, top: line, right: line, bottom: line);

  final PdfLineStyle? left;
  final PdfLineStyle? top;
  final PdfLineStyle? right;
  final PdfLineStyle? bottom;
}

/// The old name of [PdfLineStyle].
@Deprecated('Use PdfLineStyle. This goes away in 1.0.0.')
typedef PdfLine = PdfLineStyle;
