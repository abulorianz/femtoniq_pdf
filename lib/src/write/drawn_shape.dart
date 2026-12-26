import 'dart:math';

/// The outline of a shape, with places in points from the left and the top of
/// where it is drawn.
final class DrawnShape {
  final List<(String, List<double>)> _steps = <(String, List<double>)>[];

  bool get isEmpty => _steps.isEmpty;

  /// The room it takes, with the ends of its curves.
  ({double left, double right, double top, double bottom})? get box {
    ({double left, double right, double top, double bottom})? box;
    for (final (_, places) in _steps) {
      for (var i = 0; i + 1 < places.length; i += 2) {
        final (x, y) = (places[i], places[i + 1]);
        final last = box ?? (left: x, right: x, top: y, bottom: y);
        box = (
          left: min(last.left, x),
          right: max(last.right, x),
          top: min(last.top, y),
          bottom: max(last.bottom, y),
        );
      }
    }
    return box;
  }

  void moveTo(double x, double y) => _steps.add(('m', <double>[x, y]));

  void lineTo(double x, double y) => _steps.add(('l', <double>[x, y]));

  /// A curve to the last place, drawn towards the first two.
  void curveTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x,
    double y,
  ) => _steps.add(('c', <double>[x1, y1, x2, y2, x, y]));

  void close() => _steps.add(('h', const <double>[]));

  void addBox(double x, double y, double width, double height) {
    moveTo(x, y);
    lineTo(x + width, y);
    lineTo(x + width, y + height);
    lineTo(x, y + height);
    close();
  }

  void addCircle(double x, double y, double radius) {
    // How far the ends of a curve reach, for a quarter of a circle.
    final far = radius * 0.5522847498;
    moveTo(x + radius, y);
    curveTo(x + radius, y + far, x + far, y + radius, x, y + radius);
    curveTo(x - far, y + radius, x - radius, y + far, x - radius, y);
    curveTo(x - radius, y - far, x - far, y - radius, x, y - radius);
    curveTo(x + far, y - radius, x + radius, y - far, x + radius, y);
    close();
  }

  /// The commands of a page, with the shape at [left], and its top at [top]
  /// from the bottom of the page.
  String commands(double left, double top, String Function(num value) textOf) =>
      _steps
          .map((step) {
            final (command, places) = step;
            return <String>[
              for (final (i, place) in places.indexed)
                textOf(i.isEven ? left + place : top - place),
              command,
            ].join(' ');
          })
          .join('\n');
}

/// How a shape is drawn: filled, with a line along it, or both.
final class ShapeLook {
  const ShapeLook({
    this.fill,
    this.opacity = 1,
    this.line,
    this.lineWidth = 1,
    this.dashes = const <double>[],
  });

  /// Red, green and blue, a byte each.
  final int? fill;

  /// Of the fill: 1 hides what is below it.
  final double opacity;
  final int? line;
  final double lineWidth;

  /// How long the parts of the line and the gaps between them are.
  final List<double> dashes;
}
