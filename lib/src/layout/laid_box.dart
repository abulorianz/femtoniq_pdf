import 'dart:math' show max, min;

import '../font/pdf_font.dart';
import '../image/pdf_image.dart';
import '../shaping/shaped_line.dart';
import '../write/drawn_shape.dart';
import 'pdf_color.dart';
import 'pdf_text_style.dart';

part 'laid_frame.dart';
part 'laid_mark.dart';

/// Where laid out boxes are drawn. Places are counted in points from the left
/// and top edges of the page.
abstract interface class PageCanvas {
  void drawLine(ShapedLine line, {required double x, required double baseline});

  /// Fills the place behind an element. The grounds of a page are below all else
  /// on it, whenever they come: a ground that starts where a line ends would
  /// hide the line in readers that fill whole dots.
  void fillGround(
    double x,
    double top,
    double width,
    double height,
    PdfColor color,
  );

  void fill(double x, double top, double width, double height, PdfColor color);

  void drawImage(
    PdfImage image,
    double x,
    double top,
    double width,
    double height,
  );

  /// Draws [shape] from [x] and [top] on.
  void drawShape(DrawnShape shape, double x, double top, ShapeLook look);

  /// Makes a place of the page lead somewhere.
  void addLink(
    double x,
    double top,
    double width,
    double height,
    LinkTarget target,
  );

  /// Says that something others lead to starts at [top].
  void addPlace(double top, PlaceMark mark);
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
  LaidTable(
    this._header,
    List<LaidBox> rows, {
    required bool showsHeader,
    this.edge,
    this.startsPage = false,
  }) : _startsPart = showsHeader,
       _rows = <LaidBox>[
         for (final (i, row) in rows.indexed)
           if (i == 0 && showsHeader) atTop(row) else row,
       ];

  /// [row] as it stands at the top of a page or below the header.
  static LaidBox atTop(LaidBox row) => row is LaidSpaced ? row.box : row;

  final LaidBox? _header;
  final List<LaidBox> _rows;

  /// Whether it stands at the top of a page, as its columns are not those of the
  /// rows before it.
  final bool startsPage;

  /// The line along its top on each page, and where it goes.
  final TableEdge? edge;

  /// Whether it is the first of the table on its page.
  final bool _startsPart;

  /// The header, if this part shows it.
  LaidBox? get _top => _startsPart ? _header : null;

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
    if (_startsPart) edge?.paint(canvas, x, top);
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
      return (null, _part(_rows, startsPart: true));
    }
    return (
      _part(heads, startsPart: _startsPart),
      tails.isEmpty ? null : _part(tails, startsPart: true),
    );
  }

  LaidTable _part(List<LaidBox> rows, {required bool startsPart}) =>
      LaidTable(_header, rows, showsHeader: startsPart, edge: edge);
}

/// The line along the top of a table.
final class TableEdge {
  const TableEdge(this._line, {required this.left, required this.width});

  final PdfLineStyle _line;
  final double left;
  final double width;

  void paint(PageCanvas canvas, double x, double top) =>
      canvas.fill(x + left, top, width, _line.width, _line.color);
}

/// Rows of a table with empty room above them, unless they start a page.
final class LaidSpaced extends LaidBox {
  const LaidSpaced(this.box, this._space, this._edge);

  final LaidBox box;
  final double _space;
  final TableEdge? _edge;

  @override
  double get height => _space + box.height;

  @override
  void paint(PageCanvas canvas, double x, double top) {
    box.paint(canvas, x, top + _space);
    _edge?.paint(canvas, x, top + _space);
  }

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) {
    final (head, tail) = box.split(room - _space, pageHeight);
    if (head == null) return (null, box);
    return (LaidSpaced(head, _space, _edge), tail);
  }
}

/// Boxes that stay on one page, if they fit on one.
final class LaidKept extends LaidBox {
  const LaidKept(this._box);

  final LaidBox _box;

  @override
  double get height => _box.height;

  @override
  void paint(PageCanvas canvas, double x, double top) =>
      _box.paint(canvas, x, top);

  @override
  (LaidBox?, LaidBox?) split(double room, double pageHeight) =>
      height <= pageHeight + _tolerance && height > room + _tolerance
      ? (null, this)
      : _box.split(room, pageHeight);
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
