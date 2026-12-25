import '../font/pdf_font.dart';
import 'pdf_color.dart';

/// Which side a line of text starts from.
enum PdfTextDirection {
  /// Each paragraph by its first letter.
  automatic,
  leftToRight,

  /// Also for a line whose first letter is Latin, such as one of an Arabic
  /// invoice that starts with the name of a company.
  rightToLeft,
}

/// Where the lines of a text stand between its two sides.
enum PdfTextAlign {
  /// The side the text starts from: the right for Arabic, the left for Latin.
  start,
  center,

  /// The side across from [start].
  end,
}

/// How a text is drawn.
final class PdfTextStyle {
  /// [size] is in points, and [lineHeight] a multiple of the height the font
  /// asks for.
  PdfTextStyle({
    required this.font,
    this.size = 11,
    this.color = PdfColor.black,
    this.lineHeight = 1,
  }) {
    if (!(size >= 1 && size <= 1000)) {
      throw ArgumentError.value(size, 'size', 'must be from 1 to 1000');
    }
    if (!(lineHeight >= 0.5 && lineHeight <= 10)) {
      throw ArgumentError.value(
        lineHeight,
        'lineHeight',
        'must be from 0.5 to 10',
      );
    }
  }

  final PdfFont font;
  final double size;
  final PdfColor color;
  final double lineHeight;

  PdfTextStyle copyWith({
    PdfFont? font,
    double? size,
    PdfColor? color,
    double? lineHeight,
  }) => PdfTextStyle(
    font: font ?? this.font,
    size: size ?? this.size,
    color: color ?? this.color,
    lineHeight: lineHeight ?? this.lineHeight,
  );
}

/// A piece of a text with a style of its own, such as a bold word. Without a
/// [style] it has that of the text.
final class PdfTextSpan {
  const PdfTextSpan(this.text, {this.style});

  final String text;
  final PdfTextStyle? style;
}
