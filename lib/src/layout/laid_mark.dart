part of 'laid_box.dart';

/// Where a link leads.
sealed class LinkTarget {
  const LinkTarget();
}

/// To the web, a mail address, or a telephone number.
final class WebTarget extends LinkTarget {
  const WebTarget(this.address);

  final String address;
}

/// To a place of the same file.
final class PlaceTarget extends LinkTarget {
  const PlaceTarget(this.name);

  final String name;
}

/// A place that a bookmark or a link leads to.
final class PlaceMark {
  const PlaceMark({this.name, this.title, this.level = 0});

  /// For links.
  final String? name;

  /// For the bookmark, if it has one.
  final String? title;
  final int level;
}

/// A box that leads somewhere.
final class LaidLink extends LaidBox {
  const LaidLink(this._box, this._target);

  final LaidBox _box;
  final LinkTarget _target;

  @override
  double get height => _box.height;

  @override
  void paint(PageCanvas canvas, double x, double top) {
    final drawn = _DrawnPlaces(canvas);
    _box.paint(drawn, x, top);
    for (final (:left, :right, top: above, :bottom) in drawn.places) {
      canvas.addLink(left, above, right - left, bottom - above, _target);
    }
  }

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) {
    final (head, tail) = _box.split(room, pageHeight);
    return (
      head == null ? null : LaidLink(head, _target),
      tail == null ? null : LaidLink(tail, _target),
    );
  }
}

/// A box that others lead to.
final class LaidPlace extends LaidBox {
  const LaidPlace(this._box, this._mark);

  final LaidBox _box;
  final PlaceMark _mark;

  @override
  double get height => _box.height;

  @override
  void paint(PageCanvas canvas, double x, double top) {
    canvas.addPlace(top, _mark);
    _box.paint(canvas, x, top);
  }

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) {
    final (head, tail) = _box.split(room, pageHeight);
    // It is where the box starts.
    return head == null
        ? (null, tail == null ? null : LaidPlace(tail, _mark))
        : (LaidPlace(head, _mark), tail);
  }
}

/// Something that draws itself, and stays in one piece.
final class LaidDrawing extends LaidBox {
  const LaidDrawing(this.height, this._paint);

  @override
  final double height;
  final void Function(PageCanvas canvas, double x, double top) _paint;

  @override
  void paint(PageCanvas canvas, double x, double top) => _paint(canvas, x, top);

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) => (null, this);
}

typedef _Place = ({double left, double right, double top, double bottom});

/// Draws on another canvas, and keeps the places that something is drawn at:
/// one for each line of a text, so that the room beside it leads nowhere.
final class _DrawnPlaces implements PageCanvas {
  _DrawnPlaces(this._canvas);

  final PageCanvas _canvas;
  final List<_Place> _lines = <_Place>[];
  _Place? _whole;

  /// What is drawn besides text is one place, with the text in it.
  List<_Place> get places {
    final whole = _whole;
    if (whole == null) return _lines;
    return <_Place>[
      whole,
      for (final line in _lines)
        if (line.left < whole.left ||
            line.right > whole.right ||
            line.top < whole.top ||
            line.bottom > whole.bottom)
          line,
    ];
  }

  void _add(double x, double top, double width, double height) {
    final last = _whole;
    _whole = last == null
        ? (left: x, right: x + width, top: top, bottom: top + height)
        : (
            left: min(last.left, x),
            right: max(last.right, x + width),
            top: min(last.top, top),
            bottom: max(last.bottom, top + height),
          );
  }

  @override
  void drawLine(
    ShapedLine line, {
    required double x,
    required double baseline,
  }) {
    var (up, down) = (0.0, 0.0);
    for (final run in line.runs) {
      final unit = run.size / run.font.unitsPerEm;
      up = max(up, run.font.ascent * unit);
      down = max(down, -run.font.descent * unit);
    }
    if (line.width > 0) {
      _lines.add((
        left: x,
        right: x + line.width,
        top: baseline - up,
        bottom: baseline + down,
      ));
    }
    _canvas.drawLine(line, x: x, baseline: baseline);
  }

  @override
  void fillGround(
    double x,
    double top,
    double width,
    double height,
    PdfColor color,
  ) {
    _add(x, top, width, height);
    _canvas.fillGround(x, top, width, height, color);
  }

  @override
  void fill(double x, double top, double width, double height, PdfColor color) {
    _add(x, top, width, height);
    _canvas.fill(x, top, width, height, color);
  }

  @override
  void drawImage(
    PdfImage image,
    double x,
    double top,
    double width,
    double height,
  ) {
    _add(x, top, width, height);
    _canvas.drawImage(image, x, top, width, height);
  }

  @override
  void drawShape(DrawnShape shape, double x, double top, ShapeLook look) {
    if (shape.box case final box?) {
      _add(
        x + box.left,
        top + box.top,
        box.right - box.left,
        box.bottom - box.top,
      );
    }
    _canvas.drawShape(shape, x, top, look);
  }

  @override
  void addLink(
    double x,
    double top,
    double width,
    double height,
    LinkTarget target,
  ) => _canvas.addLink(x, top, width, height, target);

  @override
  void addPlace(double top, PlaceMark mark) => _canvas.addPlace(top, mark);
}
