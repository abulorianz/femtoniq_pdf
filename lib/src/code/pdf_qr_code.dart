import '../errors/pdf_code_exception.dart';
import '../layout/laid_box.dart';
import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_text_style.dart';
import '../write/drawn_shape.dart';
import 'code_place.dart';
import 'qr_data.dart';
import 'qr_matrix.dart';

/// A QR code, such as one that opens a page to pay an invoice on.
///
/// ```dart
/// PdfQrCode('https://example.com/pay/INV-1024')
/// ```
///
/// It has a white ground of its own, with the empty room around it that scanners
/// need.
final class PdfQrCode extends PdfDrawing {
  /// [size] is the width and the height in points, with the empty room. Of a
  /// long text the dots are small: make it larger, or [correction] lower.
  ///
  /// Throws a [PdfCodeException] for a text that is too long.
  PdfQrCode(
    this.data, {
    this.size = 90,
    this.correction = PdfQrCorrection.medium,
    this.color = PdfColor.black,
    this.align,
  }) : _matrix = QrMatrix(data, correction) {
    if (!(size > 0 && size.isFinite)) {
      throw ArgumentError.value(size, 'size', 'must be more than zero');
    }
  }

  /// The empty room at each side, in dots.
  static const int _quiet = 4;

  final String data;
  final double size;
  final PdfQrCorrection correction;

  /// Of the dots. A pale one cannot be scanned.
  final PdfColor color;

  /// Without one, that of the table column it is in, or
  /// [PdfTextAlign.start].
  final PdfTextAlign? align;
  final QrMatrix _matrix;

  @override
  double naturalWidth(DrawingTools tools) => size;

  @override
  LaidDrawing layIn(double width, DrawingTools tools) {
    final side = size < width ? size : width;
    final dot = side / (_matrix.size + _quiet * 2);
    // Neighbours on a line are one box, so that no thin line is seen between
    // them.
    final dots = DrawnShape();
    for (var y = 0; y < _matrix.size; y++) {
      for (var x = 0; x < _matrix.size; x++) {
        if (!_matrix.isDark(x, y)) continue;
        final start = x;
        while (x + 1 < _matrix.size && _matrix.isDark(x + 1, y)) {
          x++;
        }
        dots.addBox(
          (start + _quiet) * dot,
          (y + _quiet) * dot,
          (x + 1 - start) * dot,
          dot,
        );
      }
    }
    final left = startOf(align ?? tools.align, side, width, tools);
    return LaidDrawing(
      side,
      (canvas, x, top) => canvas
        ..drawShape(
          DrawnShape()..addBox(0, 0, side, side),
          x + left,
          top,
          const ShapeLook(fill: 0xFFFFFF),
        )
        ..drawShape(dots, x + left, top, ShapeLook(fill: color.rgb)),
    );
  }
}
