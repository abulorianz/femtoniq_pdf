import '../document/page_ends.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_page_format.dart';
import '../layout/pdf_text_style.dart';

/// Where a stamp stands on the page as it is seen.
enum PdfStampPlace {
  topLeft(0, 1),
  top(0.5, 1),
  topRight(1, 1),
  left(0, 0.5),
  center(0.5, 0.5),
  right(1, 0.5),
  bottomLeft(0, 0),
  bottom(0.5, 0),
  bottomRight(1, 0);

  const PdfStampPlace(this.across, this.up);

  /// From 0 at the left to 1 at the right.
  final double across;

  /// From 0 at the bottom to 1 at the top.
  final double up;
}

/// Something that is drawn on pages that are there already: a text such as
/// "paid", a logo, a number for each page, or a pale text behind all else.
///
/// ```dart
/// PdfStamp(
///   PdfText('مدفوع', style: PdfTextStyle(font: bold, size: 60)),
///   style: normal,
///   angle: 30,
///   opacity: 0.3,
/// )
/// ```
final class PdfStamp {
  /// [style] is for the texts of [element] that have none of their own.
  PdfStamp(
    PdfElement element, {
    required PdfTextStyle style,
    PdfStampPlace place = PdfStampPlace.center,
    PdfInsets margins = const PdfInsets.all(24),
    double? width,
    double angle = 0,
    double opacity = 1,
    bool isBehind = false,
    PdfTextDirection direction = PdfTextDirection.automatic,
    String? language,
  }) : this.each(
         (_) => element,
         style: style,
         place: place,
         margins: margins,
         width: width,
         angle: angle,
         opacity: opacity,
         isBehind: isBehind,
         direction: direction,
         language: language,
       );

  /// Another element for each page, such as its number.
  PdfStamp.each(
    this.build, {
    required this.style,
    this.place = PdfStampPlace.center,
    this.margins = const PdfInsets.all(24),
    this.width,
    this.angle = 0,
    this.opacity = 1,
    this.isBehind = false,
    this.direction = PdfTextDirection.automatic,
    this.language,
  }) {
    if (!(opacity > 0 && opacity <= 1)) {
      throw ArgumentError.value(opacity, 'opacity', 'must be above 0, up to 1');
    }
    if (!angle.isFinite) throw ArgumentError.value(angle, 'angle');
    final width = this.width;
    if (width != null && !(width > 0 && width.isFinite)) {
      throw ArgumentError.value(width, 'width', 'must be above 0');
    }
  }

  /// Is called once for each page, with its number in the new file.
  final PdfPageEndBuilder build;
  final PdfTextStyle style;
  final PdfStampPlace place;

  /// The room between the stamp and the edges of the page.
  final PdfInsets margins;

  /// In points, for a text that goes over several lines. Without it, the stamp
  /// is as wide as what is in it.
  ///
  /// A stamp that is too large for the page is drawn smaller, as a whole.
  final double? width;

  /// How far it is turned to the left, in degrees.
  final double angle;

  /// 1 hides what is below, and 0.2 is a pale one.
  final double opacity;

  /// Whether it is below what the page draws. A page that draws a ground of its
  /// own, such as a scanned one, hides it.
  final bool isBehind;
  final PdfTextDirection direction;
  final String? language;
}
