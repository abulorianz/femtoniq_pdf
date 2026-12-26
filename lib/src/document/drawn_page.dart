import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../image/pdf_image.dart';
import '../layout/laid_box.dart';
import '../layout/pdf_color.dart';
import '../shaping/shaped_line.dart';
import '../write/drawn_shape.dart';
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

  /// Where the page leads somewhere, from its left and bottom edges.
  final List<PageLink> links = <PageLink>[];

  /// What others lead to, and how far up it is.
  final List<({PlaceMark mark, double y})> places =
      <({PlaceMark mark, double y})>[];

  @override
  void drawShape(DrawnShape shape, double x, double top, ShapeLook look) =>
      _content.addShape(shape, x, _height - top, look);

  @override
  void addLink(
    double x,
    double top,
    double width,
    double height,
    LinkTarget target,
  ) => links.add((
    left: x,
    bottom: _height - top - height,
    right: x + width,
    top: _height - top,
    target: target,
  ));

  @override
  void addPlace(double top, PlaceMark mark) =>
      places.add((mark: mark, y: _height - top));
}

typedef PageLink = ({
  double left,
  double bottom,
  double right,
  double top,
  LinkTarget target,
});
