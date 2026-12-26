part of 'laid_box.dart';

/// A box on a coloured ground with lines around and across it, all inside of
/// its edges. Each part of a divided one has them all.
final class LaidFrame extends LaidBox {
  LaidFrame(
    this._box,
    this._width, {
    this.left = 0,
    this.fill,
    this.top,
    this.bottom,
    this.uprights = const <Upright>[],
  });

  final LaidBox _box;
  final double _width;

  /// Where the frame starts. Its box does not move with it.
  final double left;
  final PdfColor? fill;
  final PdfLineStyle? top;
  final PdfLineStyle? bottom;
  final List<Upright> uprights;

  @override
  double get height => _box.height;

  @override
  void paint(PageCanvas canvas, double x, double top) {
    final start = x + left;
    if (fill case final ground?) {
      canvas.fillGround(start, top, _width, height, ground);
    }
    for (final (x: at, :line) in uprights) {
      canvas.fill(start + at, top, line.width, height, line.color);
    }
    if (this.top case final line?) {
      canvas.fill(start, top, _width, line.width, line.color);
    }
    if (bottom case final line?) {
      final y = top + height - line.width;
      canvas.fill(start, y, _width, line.width, line.color);
    }
    _box.paint(canvas, x, top);
  }

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) {
    final (head, tail) = _box.split(room, pageHeight);
    return (_framed(head), _framed(tail));
  }

  LaidBox? _framed(LaidBox? box) => box == null
      ? null
      : LaidFrame(
          box,
          _width,
          left: left,
          fill: fill,
          top: top,
          bottom: bottom,
          uprights: uprights,
        );
}

/// A line from the top to the bottom of a frame, with its left side [x] from that of
/// the frame.
typedef Upright = ({double x, PdfLineStyle line});

final class LaidRule extends LaidBox {
  const LaidRule(this._width, this._line);

  final double _width;
  final PdfLineStyle _line;

  @override
  double get height => _line.width;

  @override
  void paint(PageCanvas canvas, double x, double top) =>
      canvas.fill(x, top, _width, height, _line.color);

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) => (null, this);
}

/// A picture, [_x] from the left.
final class LaidPicture extends LaidBox {
  const LaidPicture(this._image, this._x, this._width, this.height);

  final PdfImage _image;
  final double _x;
  final double _width;

  @override
  final double height;

  @override
  void paint(PageCanvas canvas, double x, double top) =>
      canvas.drawImage(_image, x + _x, top, _width, height);

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) => (null, this);
}
