import '../image/pdf_image.dart';
import '../objects/pdf_number_text.dart';
import '../shaping/shaped_line.dart';
import 'fill_color.dart';
import 'font_set.dart';
import 'image_set.dart';
import 'text_content.dart';

/// Writes the drawing commands of a page. Places are in points from its left
/// and bottom edges.
final class PageContent {
  PageContent(FontSet fonts, this._images) {
    _text = TextContent(fonts, out: _out, color: _color);
  }

  final ImageSet _images;

  /// What is behind all else on the page, with a colour of its own.
  final StringBuffer _grounds = StringBuffer();
  final FillColor _groundColor = FillColor();

  final StringBuffer _out = StringBuffer();
  final FillColor _color = FillColor();
  late final TextContent _text;

  @override
  String toString() => _grounds.isEmpty ? '$_out' : 'q\n${_grounds}Q\n$_out';

  void addLine(ShapedLine line, {required double x, required double y}) =>
      _text.addLine(line, x: x, y: y);

  void fillGround(double x, double y, double width, double height, int rgb) =>
      _grounds
        ..write(_groundColor.changeTo(rgb))
        ..writeln(_filled(x, y, width, height));

  void fill(double x, double y, double width, double height, int rgb) => _out
    ..write(_color.changeTo(rgb))
    ..writeln(_filled(x, y, width, height));

  static String _filled(double x, double y, double width, double height) =>
      '${_numbers(<double>[x, y, width, height])} re f';

  void addImage(
    PdfImage image, {
    required double x,
    required double y,
    required double width,
    required double height,
  }) {
    // Where the right and the top of the stored picture go, and its lower left
    // corner, each across and up, in a square that is one wide.
    final [a, b, c, d, e, f] = switch (image.stored.orientation) {
      2 => const <int>[-1, 0, 0, 1, 1, 0],
      3 => const <int>[-1, 0, 0, -1, 1, 1],
      4 => const <int>[1, 0, 0, -1, 0, 1],
      5 => const <int>[0, -1, -1, 0, 1, 1],
      6 => const <int>[0, -1, 1, 0, 0, 1],
      7 => const <int>[0, 1, 1, 0, 0, 0],
      8 => const <int>[0, 1, -1, 0, 1, 0],
      _ => const <int>[1, 0, 0, 1, 0, 0],
    };
    final matrix = _numbers(<double>[
      a * width,
      b * height,
      c * width,
      d * height,
      x + e * width,
      y + f * height,
    ]);
    _out.writeln('q $matrix cm /${_images.nameOf(image)} Do Q');
  }

  static String _numbers(List<double> values) =>
      values.map(pdfNumberText).join(' ');
}
