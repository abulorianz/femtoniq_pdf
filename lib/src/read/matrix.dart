import 'dart:math';

/// How a part of a page is moved, turned and stretched: a point goes to
/// `(a x + c y + e, b x + d y + f)`.
final class Matrix {
  const Matrix(this.a, this.b, this.c, this.d, this.e, this.f);

  const Matrix.move(double x, double y) : this(1, 0, 0, 1, x, y);

  static const Matrix none = Matrix(1, 0, 0, 1, 0, 0);

  final double a;
  final double b;
  final double c;
  final double d;
  final double e;
  final double f;

  /// First this one, then [next].
  Matrix then(Matrix next) => Matrix(
    a * next.a + b * next.c,
    a * next.b + b * next.d,
    c * next.a + d * next.c,
    c * next.b + d * next.d,
    e * next.a + f * next.c + next.e,
    e * next.b + f * next.d + next.f,
  );

  Point<double> place(double x, double y) =>
      Point<double>(a * x + c * y + e, b * x + d * y + f);

  /// The box around another one, once that is moved.
  ({double left, double right, double top, double bottom}) boxOf(
    double left,
    double right,
    double top,
    double bottom,
  ) {
    final corners = <Point<double>>[
      place(left, bottom),
      place(right, bottom),
      place(left, top),
      place(right, top),
    ];
    return (
      left: corners.map((corner) => corner.x).reduce(min),
      right: corners.map((corner) => corner.x).reduce(max),
      top: corners.map((corner) => corner.y).reduce(max),
      bottom: corners.map((corner) => corner.y).reduce(min),
    );
  }

  /// Brings back what this one moved.
  Matrix get inverse {
    final scale = a * d - b * c;
    return Matrix(
      d / scale,
      -b / scale,
      -c / scale,
      a / scale,
      (c * f - d * e) / scale,
      (b * e - a * f) / scale,
    );
  }

  bool get isFinite =>
      a.isFinite &&
      b.isFinite &&
      c.isFinite &&
      d.isFinite &&
      e.isFinite &&
      f.isFinite;
}

/// The cosine and sine of [angle] in degrees. They are exact for the four ways a
/// page can lie.
(double, double) turnOf(int angle) => switch (angle) {
  0 => (1, 0),
  90 => (0, 1),
  180 => (-1, 0),
  270 => (0, -1),
  _ => (cos(angle * pi / 180), sin(angle * pi / 180)),
};
