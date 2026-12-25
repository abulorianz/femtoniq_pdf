import 'dart:math' show max;

import '../shaping/shaped_line.dart';
import 'pdf_text_style.dart';

/// Where laid out boxes are drawn. Places are counted in points from the left
/// and top edges of the page.
abstract interface class PageCanvas {
  void drawLine(ShapedLine line, {required double x, required double baseline});
}

/// An element whose lines and places are known, for a width.
sealed class LaidBox {
  const LaidBox();

  double get height;

  void paint(PageCanvas canvas, double x, double top);

  /// Divides a box that is higher than [room]: the part that fits, `null` if
  /// none does, and the rest. A row that fits on a page of [pageHeight] stays
  /// whole.
  (LaidBox?, LaidBox?) split(double room, double pageHeight);
}

/// Boxes at places of their own, one below the other.
final class LaidStack extends LaidBox {
  LaidStack(this._boxes, this._spacing);

  final List<LaidBox> _boxes;
  final double _spacing;

  @override
  late final double height =
      _boxes.fold(0.0, (sum, box) => sum + box.height) +
      (_boxes.isEmpty ? 0 : (_boxes.length - 1) * _spacing);

  @override
  void paint(PageCanvas canvas, double x, double top) {
    var y = top;
    for (final box in _boxes) {
      box.paint(canvas, x, y);
      y += box.height + _spacing;
    }
  }

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) {
    var left = room;
    for (final (i, box) in _boxes.indexed) {
      if (box.height > left + _tolerance) {
        final (head, tail) = box.split(left, pageHeight);
        return (
          _stackOf(<LaidBox>[..._boxes.take(i), ?head]),
          _stackOf(<LaidBox>[?tail, ..._boxes.skip(i + 1)]),
        );
      }
      left -= box.height + _spacing;
    }
    return (this, null);
  }

  LaidBox? _stackOf(List<LaidBox> boxes) =>
      boxes.isEmpty ? null : LaidStack(boxes, _spacing);
}

/// Rows below each other. Each part of a divided table starts with the
/// [_header].
final class LaidTable extends LaidBox {
  LaidTable(this._header, this._rows, {required bool showsHeader})
    : _top = showsHeader ? _header : null;

  /// Parts of one table that follow each other.
  factory LaidTable.joined(List<LaidTable> parts) => LaidTable(
    parts.isEmpty ? null : parts.first._header,
    <LaidBox>[for (final part in parts) ...part._rows],
    showsHeader: true,
  );

  final LaidBox? _header;
  final List<LaidBox> _rows;

  /// The header, if this part shows it.
  final LaidBox? _top;

  double get _topHeight => _top?.height ?? 0;

  @override
  late final double height = _rows.fold(
    _topHeight,
    (sum, row) => sum + row.height,
  );

  @override
  void paint(PageCanvas canvas, double x, double top) {
    _top?.paint(canvas, x, top);
    var y = top + _topHeight;
    for (final row in _rows) {
      row.paint(canvas, x, y);
      y += row.height;
    }
  }

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) {
    var left = room - _topHeight;
    var count = 0;
    while (count < _rows.length && _rows[count].height <= left + _tolerance) {
      left -= _rows[count].height;
      count++;
    }
    final heads = _rows.take(count).toList();
    final tails = _rows.skip(count).toList();
    if (tails.isNotEmpty && left > 0) {
      // A row that fits below the header of a new page stays whole.
      final most = pageHeight - (_header?.height ?? 0);
      final (head, tail) = tails.first.split(left, most);
      if (head != null) {
        heads.add(head);
        tails.removeAt(0);
        if (tail != null) tails.insert(0, tail);
      }
    }
    // A header never stands alone at the end of a page.
    if (heads.isEmpty) {
      return (null, LaidTable(_header, _rows, showsHeader: true));
    }
    return (
      LaidTable(_header, heads, showsHeader: _top != null),
      tails.isEmpty ? null : LaidTable(_header, tails, showsHeader: true),
    );
  }
}

/// Boxes side by side, each at its place from the left.
final class LaidRow extends LaidBox {
  LaidRow(this._boxes);

  final List<({double x, LaidBox box})> _boxes;

  @override
  late final double height = _boxes.fold(
    0,
    (most, cell) => cell.box.height > most ? cell.box.height : most,
  );

  @override
  void paint(PageCanvas canvas, double x, double top) {
    for (final cell in _boxes) {
      cell.box.paint(canvas, x + cell.x, top);
    }
  }

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) {
    if (height <= room + _tolerance) return (this, null);
    if (height <= pageHeight + _tolerance) return (null, this);
    final heads = <({double x, LaidBox box})>[];
    final tails = <({double x, LaidBox box})>[];
    for (final (:x, :box) in _boxes) {
      final (head, tail) = box.height <= room + _tolerance
          ? (box, null)
          : box.split(room, pageHeight);
      // Each part goes on from what all of the row can show, or not at all.
      if (head == null && tail != null) return (null, this);
      if (head != null) heads.add((x: x, box: head));
      if (tail != null) tails.add((x: x, box: tail));
    }
    return (LaidRow(heads), tails.isEmpty ? null : LaidRow(tails));
  }
}

final class LaidPadding extends LaidBox {
  LaidPadding(this._box, {this.left = 0, this.top = 0, this.bottom = 0});

  final LaidBox _box;
  final double left;
  final double top;
  final double bottom;

  @override
  double get height => top + _box.height + bottom;

  @override
  void paint(PageCanvas canvas, double x, double top) =>
      _box.paint(canvas, x + left, top + this.top);

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) {
    final inside = room - top;
    if (_box.height <= inside + _tolerance) {
      // Only the room below does not fit.
      return (LaidPadding(_box, left: left, top: top), null);
    }
    final (head, tail) = _box.split(inside, pageHeight - top - bottom);
    if (head == null) return (null, this);
    return (
      LaidPadding(head, left: left, top: top),
      tail == null ? null : LaidPadding(tail, left: left, bottom: bottom),
    );
  }
}

final class LaidSpace extends LaidBox {
  const LaidSpace(this.height);

  @override
  final double height;

  @override
  void paint(PageCanvas canvas, double x, double top) {}

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) =>
      (LaidSpace(max(0, room)), null);
}

/// A line and the room it takes: [height] in all, with the letters standing
/// [baseline] below its top.
typedef TextLine = ({ShapedLine line, double height, double baseline});

final class LaidText extends LaidBox {
  LaidText(this._lines, this._width, this._align);

  final List<TextLine> _lines;
  final double _width;
  final PdfTextAlign _align;

  @override
  late final double height = _lines.fold(0, (sum, line) => sum + line.height);

  @override
  void paint(PageCanvas canvas, double x, double top) {
    var y = top;
    for (final (:line, :height, :baseline) in _lines) {
      final free = _width - line.width;
      final before = switch (_align) {
        PdfTextAlign.center => free / 2,
        PdfTextAlign.start => line.isRightToLeft ? free : 0.0,
        PdfTextAlign.end => line.isRightToLeft ? 0.0 : free,
      };
      canvas.drawLine(line, x: x + before, baseline: y + baseline);
      y += height;
    }
  }

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) {
    var left = room;
    var count = 0;
    while (count < _lines.length && _lines[count].height <= left + _tolerance) {
      left -= _lines[count].height;
      count++;
    }
    LaidBox? part(Iterable<TextLine> lines) =>
        lines.isEmpty ? null : LaidText(lines.toList(), _width, _align);
    return (part(_lines.take(count)), part(_lines.skip(count)));
  }
}

/// Heights are sums of many small numbers. This much is no overflow.
const double _tolerance = 0.001;
