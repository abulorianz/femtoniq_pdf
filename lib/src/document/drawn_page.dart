import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../image/pdf_image.dart';
import '../layout/laid_box.dart';
import '../layout/pdf_color.dart';
import '../shaping/shaped_line.dart';
import '../write/page_content.dart';

/// A page that is being filled.
final class DrawnPage implements PageCanvas {
  DrawnPage(this._height, this._content);

  final double _height;
  final PageContent _content;

  Uint8List get bytes => latin1.encode(_content.toString());

  @override
  void drawLine(
    ShapedLine line, {
    required double x,
    required double baseline,
  }) => _content.addLine(line, x: x, y: _height - baseline);

  @override
  void fillGround(
    double x,
    double top,
    double width,
    double height,
    PdfColor color,
  ) => _content.fillGround(x, _height - top - height, width, height, color.rgb);

  @override
  void fill(
    double x,
    double top,
    double width,
    double height,
    PdfColor color,
  ) => _content.fill(x, _height - top - height, width, height, color.rgb);

  @override
  void drawImage(
    PdfImage image,
    double x,
    double top,
    double width,
    double height,
  ) => _content.addImage(
    image,
    x: x,
    y: _height - top - height,
    width: width,
    height: height,
  );
}
