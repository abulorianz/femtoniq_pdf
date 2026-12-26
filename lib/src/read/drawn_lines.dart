import 'dart:math';

import 'matrix.dart';

/// A straight line that goes across the page or up it, where it is seen.
final class DrawnLine {
  const DrawnLine(this.at, this.from, this.to, {required this.isUp});

  final bool isUp;

  /// How far up a line across is, or how far across a line up is.
  final double at;
  final double from;
  final double to;

  /// The line on a page that is turned to the right by a quarter, a half or
  /// three quarters of a turn, with this [cosine] and [sine].
  DrawnLine turned(double cosine, double sine) {
    final (x1, y1, x2, y2) = isUp ? (at, from, at, to) : (from, at, to, at);
    final (a, b) = (x1 * cosine + y1 * sine, x2 * cosine + y2 * sine);
    final (c, d) = (y1 * cosine - x1 * sine, y2 * cosine - x2 * sine);
    return isUp == (sine == 0)
        ? DrawnLine(a, min(c, d), max(c, d), isUp: true)
        : DrawnLine(c, min(a, b), max(a, b), isUp: false);
  }
}

/// Follows the paths of a page, and collects the straight lines that borders are
/// made of. A thin filled box counts as a line, as many programs draw one so.
final class DrawnLines {
  /// A page with more than this is a drawing or a map.
  static const int _most = 100000;

  /// The widest line of a border, in points.
  static const double _widest = 4;

  final List<DrawnLine> _found = <DrawnLine>[];
  final List<(Point<double>, Point<double>)> _path =
      <(Point<double>, Point<double>)>[];
  final List<(Point<double>, Point<double>)> _boxes =
      <(Point<double>, Point<double>)>[];
  Point<double>? _start;
  Point<double>? _current;
  var _isDrawing = false;

  /// Empty for a page that is a drawing.
  List<DrawnLine> get found => _isDrawing ? const <DrawnLine>[] : _found;

  void moveTo(double x, double y, Matrix page) =>
      _start = _current = page.place(x, y);

  void lineTo(double x, double y, Matrix page) {
    final to = page.place(x, y);
    if (_current case final from?) _path.add((from, to));
    _current = to;
    _checkCount();
  }

  /// A curve is no line of a table. The path goes on where it ends.
  void curveTo(double x, double y, Matrix page) => _current = page.place(x, y);

  void close() {
    if ((_current, _start) case (final from?, final to?)) {
      _path.add((from, to));
      _current = to;
    }
  }

  void addBox(double x, double y, double width, double height, Matrix page) {
    _boxes.add((page.place(x, y), page.place(x + width, y + height)));
    _start = _current = page.place(x, y);
    _checkCount();
  }

  /// Ends the path, drawn with a pen or filled.
  void paint({required bool isStroked}) {
    for (final (a, b) in _boxes) {
      final left = min(a.x, b.x);
      final right = max(a.x, b.x);
      final bottom = min(a.y, b.y);
      final top = max(a.y, b.y);
      final (width, height) = (right - left, top - bottom);
      if (width <= _widest || height <= _widest) {
        if (width > height) {
          _add((bottom + top) / 2, left, right, isUp: false);
        } else {
          _add((left + right) / 2, bottom, top, isUp: true);
        }
      } else if (isStroked) {
        _add(bottom, left, right, isUp: false);
        _add(top, left, right, isUp: false);
        _add(left, bottom, top, isUp: true);
        _add(right, bottom, top, isUp: true);
      }
    }
    if (isStroked) {
      for (final (a, b) in _path) {
        if ((a.y - b.y).abs() < 0.5) {
          _add((a.y + b.y) / 2, min(a.x, b.x), max(a.x, b.x), isUp: false);
        } else if ((a.x - b.x).abs() < 0.5) {
          _add((a.x + b.x) / 2, min(a.y, b.y), max(a.y, b.y), isUp: true);
        }
      }
    } else if (_path.length >= 3) {
      _addThin();
    }
    forget();
  }

  /// A filled path of four sides can be a line too.
  void _addThin() {
    final all = <Point<double>>[
      for (final (a, b) in _path) ...<Point<double>>[a, b],
    ];
    final left = all.map((point) => point.x).reduce(min);
    final right = all.map((point) => point.x).reduce(max);
    final bottom = all.map((point) => point.y).reduce(min);
    final top = all.map((point) => point.y).reduce(max);
    if (top - bottom <= _widest && right - left > top - bottom) {
      _add((bottom + top) / 2, left, right, isUp: false);
    } else if (right - left <= _widest) {
      _add((left + right) / 2, bottom, top, isUp: true);
    }
  }

  /// Ends the path with nothing drawn.
  void forget() {
    _path.clear();
    _boxes.clear();
    _start = _current = null;
  }

  void _add(double at, double from, double to, {required bool isUp}) {
    if (!at.isFinite || !from.isFinite || !to.isFinite) return;
    _found.add(DrawnLine(at, from, to, isUp: isUp));
    _checkCount();
  }

  void _checkCount() {
    if (_found.length + _path.length + _boxes.length <= _most) return;
    _isDrawing = true;
    _found.clear();
    _path.clear();
    _boxes.clear();
  }
}
