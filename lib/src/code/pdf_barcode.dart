import 'dart:math';

import '../errors/pdf_code_exception.dart';
import '../layout/laid_box.dart';
import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_text_style.dart';
import '../write/drawn_shape.dart';
import 'bar_patterns.dart';
import 'code_place.dart';

/// A barcode, with its text below it.
///
/// ```dart
/// PdfBarcode.code128('INV-1024')
/// PdfBarcode.ean13('629104150021')
/// ```
///
/// It has a white ground of its own, with the empty room at both sides that
/// scanners need.
final class PdfBarcode extends PdfDrawing {
  /// For letters, digits and signs of ASCII, such as the number of an invoice.
  ///
  /// [lineWidth] is that of the thinnest line, in points.
  PdfBarcode.code128(
    String data, {
    double height = 36,
    double lineWidth = 1,
    bool showsText = true,
    PdfTextStyle? style,
    PdfTextAlign? align,
  }) : this._(
         code128Of(data),
         data,
         height,
         lineWidth,
         showsText,
         style,
         align,
       );

  /// For goods: 13 digits, or 12, whose last one is then worked out.
  ///
  /// Throws a [PdfCodeException] when the last of 13 digits does not fit the
  /// others.
  factory PdfBarcode.ean13(
    String data, {
    double height = 50,
    double lineWidth = 1,
    bool showsText = true,
    PdfTextStyle? style,
    PdfTextAlign? align,
  }) {
    final (:pattern, :digits) = ean13Of(data);
    return PdfBarcode._(
      pattern,
      digits,
      height,
      lineWidth,
      showsText,
      style,
      align,
    );
  }

  PdfBarcode._(
    this._pattern,
    this.data,
    this.height,
    this.lineWidth,
    this.showsText,
    this.style,
    this.align,
  ) {
    for (final (value, name) in <(double, String)>[
      (height, 'height'),
      (lineWidth, 'lineWidth'),
    ]) {
      if (!(value > 0 && value.isFinite)) {
        throw ArgumentError.value(value, name, 'must be more than zero');
      }
    }
  }

  /// The empty room at each side, in lines.
  static const int _quiet = 11;

  /// Printers and scanners lose thinner lines, about 0.19 mm.
  static const double _thinnest = 0.54;

  final BarPattern _pattern;

  /// What a scanner reads.
  final String data;

  /// Of the lines, without the text.
  final double height;
  final double lineWidth;
  final bool showsText;

  /// Of the text below the lines.
  final PdfTextStyle? style;

  /// Without one, that of the table column it is in, or
  /// [PdfTextAlign.start].
  final PdfTextAlign? align;

  late final int _lines =
      _pattern.fold(0, (sum, width) => sum + width) + _quiet * 2;

  @override
  double naturalWidth(DrawingTools tools) => _lines * lineWidth;

  @override
  LaidDrawing layIn(double width, DrawingTools tools) {
    final line = min(lineWidth, width / _lines);
    if (line < min(_thinnest, lineWidth)) {
      throw PdfCodeException(PdfCodeError.tooWide, data);
    }
    final whole = _lines * line;
    final bars = DrawnShape();
    var x = _quiet * line;
    for (final (i, size) in _pattern.indexed) {
      if (i.isEven) bars.addBox(x, 0, size * line, height);
      x += size * line;
    }
    final text = showsText
        ? tools.lay(
            PdfText(
              // Read from left to right, whatever the lines around it do.
              '\u2066$data\u2069',
              style: style ?? tools.style,
              align: PdfTextAlign.center,
              isWhole: true,
            ),
            whole,
          )
        : null;
    final all = height + (text == null ? 0 : text.height + 2);
    final left = startOf(align ?? tools.align, whole, width, tools);
    return LaidDrawing(all, (canvas, x, top) {
      canvas
        ..drawShape(
          DrawnShape()..addBox(0, 0, whole, all),
          x + left,
          top,
          const ShapeLook(fill: 0xFFFFFF),
        )
        ..drawShape(bars, x + left, top, ShapeLook(fill: PdfColor.black.rgb));
      text?.paint(canvas, x + left, top + height + 2);
    });
  }
}
