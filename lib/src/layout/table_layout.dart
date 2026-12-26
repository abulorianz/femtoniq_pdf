import 'dart:math' show max;

import 'element_layout.dart';
import 'laid_box.dart';
import 'pdf_color.dart';
import 'pdf_element.dart';
import 'pdf_table_look.dart';
import 'pdf_text_style.dart';
import 'share_widths.dart';

/// Rows that no page divides, with the numbers of the first and the last.
typedef TableBlock = ({
  List<({PdfTableRow row, bool isStriped})> rows,
  int first,
  int last,
  bool isFoot,
});

/// Lays out a table for a width, row by row.
final class TableLayout {
  TableLayout(this._layout, this._table, this._width, this._look) {
    if (_table.columns.isEmpty) {
      throw ArgumentError.value(0, 'columns', 'must be one or more');
    }
    <PdfLineStyle?>[
      _table.look.headerLine,
      _table.look.rowLine,
      _table.look.columnLine,
    ].forEach(ElementLayout.checkLine);
  }

  /// The rows that say how wide a column is that fits what is in it.
  static const int _measured = 100;

  /// A column that would gain less than this, in points, stays as it is.
  static const double _leastGain = 0.1;

  final ElementLayout _layout;
  final PdfTable _table;
  final double _width;

  /// For what neither a cell nor its column says.
  final TextLook _look;

  /// What each column that fits asks for.
  final Map<int, double> _wanted = <int, double>{};
  List<double> _widths = const <double>[];
  LaidBox? _header;

  /// Each row as a table of its own, the first one with the header. The header
  /// alone when there are no rows. Rows that stay together are one.
  Iterable<LaidTable> layRows() sync* {
    var isFirst = true;
    for (final block in blocks()) {
      final before = _widths;
      final box = layBlock(block);
      final hasWidened = !identical(before, _widths);
      yield LaidTable(
        _header,
        <LaidBox>[box],
        edge: _edge,
        showsHeader: isFirst || hasWidened,
        startsPage: !isFirst && hasWidened,
      );
      isFirst = false;
    }
    if (isFirst && _header != null) yield top(const <PdfTableRow>[]);
  }

  /// Finds the first widths, and gives the rows as they come, and the foot.
  Iterable<TableBlock> blocks() sync* {
    final rows = _checkedRows().iterator;
    final foot = _checkedFoot();
    final first = <PdfTableRow>[];
    while (first.length < _measured && rows.moveNext()) {
      first.add(rows.current);
    }
    _measure(<PdfTableRow>[...first, ...foot]);
    yield* _blocksOf(() sync* {
      yield* first;
      first.clear();
      while (rows.moveNext()) {
        yield rows.current;
      }
    }(), isFoot: false);
    yield* _blocksOf(foot, isFoot: true);
  }

  Iterable<TableBlock> _blocksOf(
    Iterable<PdfTableRow> rows, {
    required bool isFoot,
  }) sync* {
    var block = <({PdfTableRow row, bool isStriped})>[];
    var number = 0;
    var stripe = 0;
    TableBlock take() => (
      rows: block,
      first: number - block.length,
      last: number - 1,
      isFoot: isFoot,
    );
    for (final row in rows) {
      stripe = row.fill == null ? stripe + 1 : 0;
      number++;
      block.add((row: row, isStriped: stripe > 0 && stripe.isEven));
      if (row.staysWithNext) continue;
      yield take();
      block = <({PdfTableRow row, bool isStriped})>[];
    }
    if (block.isNotEmpty) yield take();
  }

  /// The rows of [block] below each other, all with the same widths.
  LaidBox layBlock(TableBlock block) {
    while (true) {
      final before = _widths;
      final boxes = <LaidBox>[
        for (final (:row, :isStriped) in block.rows) _layRow(row, isStriped),
      ];
      if (boxes.length == 1) return _spaced(boxes.single, block.rows.first.row);
      if (!identical(before, _widths)) continue;
      if (boxes.isEmpty) return const LaidSpace(0);
      final stack = LaidStack(<LaidBox>[
        boxes.first,
        for (var i = 1; i < boxes.length; i++)
          _spaced(boxes[i], block.rows[i].row),
      ], 0);
      return _spaced(LaidKept(stack), block.rows.first.row);
    }
  }

  LaidBox _spaced(LaidBox box, PdfTableRow row) =>
      row.spaceAbove == 0 ? box : LaidSpaced(box, row.spaceAbove, _edge);

  /// Rows that belong to a page and not to the table.
  LaidBox layPageRows(List<PdfTableRow> rows) {
    for (final row in rows) {
      _checkedRow(row, 'pageRows');
    }
    return layBlock((
      rows: <({PdfTableRow row, bool isStriped})>[
        for (final row in rows) (row: row, isStriped: false),
      ],
      first: 0,
      last: 0,
      isFoot: false,
    ));
  }

  /// The top of the table on a page: its header, and [rows] below it.
  LaidTable top(List<PdfTableRow> rows) {
    final box = layPageRows(rows);
    return LaidTable(
      _header,
      <LaidBox>[if (rows.isNotEmpty) box],
      edge: _edge,
      showsHeader: true,
    );
  }

  /// Another object whenever the columns have changed.
  Object get widths => _widths;

  /// The table as one box, with the same widths all the way.
  LaidTable layWhole() {
    final all = blocks().toList();
    while (true) {
      final before = _widths;
      final boxes = <LaidBox>[for (final block in all) layBlock(block)];
      if (identical(before, _widths)) {
        return LaidTable(_header, boxes, edge: _edge, showsHeader: true);
      }
    }
  }

  /// How wide the table would be with no line broken, by the rows that are
  /// measured.
  double naturalWidth() {
    final rows = <PdfTableRow>[
      ..._checkedRows().take(_measured),
      ..._checkedFoot(),
    ];
    return _layout.naturalWidthOf(
      _columnWidths,
      spacing: 0,
      widthOf: (i) => _fitWidth(i, rows),
    );
  }

  List<PdfWidth> get _columnWidths => <PdfWidth>[
    for (final column in _table.columns) column.width,
  ];

  Iterable<PdfTableRow> _checkedRows() sync* {
    var count = 0;
    for (final row in _table.styledRows) {
      yield _checkedRow(row, 'row $count');
      count++;
    }
  }

  List<PdfTableRow> _checkedFoot() => <PdfTableRow>[
    for (final (i, row) in _table.foot.indexed) _checkedRow(row, 'foot $i'),
  ];

  PdfTableRow _checkedRow(PdfTableRow row, String name) {
    if (!(row.spaceAbove >= 0 && row.spaceAbove.isFinite)) {
      throw ArgumentError.value(
        row.spaceAbove,
        'spaceAbove',
        'must not be negative',
      );
    }
    final spans = row.spans;
    if (spans == null) {
      _checked(row.cells, name);
      return row;
    }
    final wanted = _table.columns.length;
    final isRight =
        spans.length == row.cells.length &&
        spans.every((span) => span > 0) &&
        spans.fold(0, (sum, span) => sum + span) == wanted;
    if (isRight) return row;
    throw ArgumentError.value(
      spans,
      name,
      'must have a span for each cell, $wanted columns in all',
    );
  }

  /// Each cell of [row] with its first column, and how many it goes over.
  static Iterable<({PdfElement cell, int column, int span})> _placesOf(
    PdfTableRow row,
  ) sync* {
    var column = 0;
    for (final (i, cell) in row.cells.indexed) {
      final span = row.spans?[i] ?? 1;
      yield (cell: cell, column: column, span: span);
      column += span;
    }
  }

  List<PdfElement> _checked(List<PdfElement> row, String name) {
    final wanted = _table.columns.length;
    if (row.length == wanted) return row;
    throw ArgumentError.value(
      row.length,
      name,
      'must have one cell for each of the $wanted columns',
    );
  }

  /// Finds the first widths, by the header and [rows].
  void _measure(List<PdfTableRow> rows) {
    for (final (i, width) in _columnWidths.indexed) {
      if (width is PdfFitWidth) _wanted[i] = _fitWidth(i, rows);
    }
    _setWidths(_shared(_wanted));
  }

  List<double> _shared(Map<int, double> wanted) => shareWidths(
    _columnWidths,
    _width,
    spacing: 0,
    fitWidthOf: (i) => wanted[i]!,
  );

  void _setWidths(List<double> widths) {
    _widths = widths;
    final header = _table.header;
    if (header == null) return;
    _header = _place(
      <LaidBox>[
        for (final (i, cell) in _checked(header, 'header').indexed)
          _layout.lay(_padded(cell), widths[i], _headerLookOf(i)),
      ],
      widths,
      fill: _table.look.headerFill,
      line: _table.look.headerLine,
    );
  }

  double _fitWidth(int column, List<PdfTableRow> rows) {
    final header = _table.header;
    final look = _lookOf(column);
    final padding = _table.cellPadding.horizontal;
    return <double>[
      if (header != null)
        _layout.naturalWidth(
          _padded(_checked(header, 'header')[column]),
          _headerLookOf(column),
        ),
      _layout.longestWidth(_table.columns[column].width, look) + padding,
      for (final row in rows)
        for (final place in _placesOf(row))
          // A cell over several columns takes the room that the others need.
          if (place.column == column && place.span == 1)
            _layout.naturalWidth(
              _padded(place.cell),
              _lookOf(column, style: row.style),
            ),
    ].fold(0, max);
  }

  /// Lays out a row, and widens the columns for a number that needs it.
  LaidBox _layRow(PdfTableRow row, bool isStriped) {
    // The columns that cannot be as wide as this row asks for.
    final full = <int>{};
    while (true) {
      final boxes = <LaidBox>[];
      final widths = <double>[];
      for (final (cell: cell, column: i, span: span) in _placesOf(row)) {
        final canWiden =
            span == 1 && _wanted.containsKey(i) && !full.contains(i);
        final width = _widths.skip(i).take(span).fold(0.0, _sum);
        widths.add(width);
        try {
          boxes.add(
            _layout.lay(
              _padded(cell),
              width,
              _lookOf(i, style: row.style, mayShrink: !canWiden),
            ),
          );
        } on NumberNeedsRoom catch (number) {
          if (!_widen(i, number)) full.add(i);
          break;
        }
      }
      if (boxes.length == row.cells.length) {
        return _place(
          boxes,
          widths,
          fill: row.fill ?? (isStriped ? _table.look.stripeFill : null),
          line: _table.look.rowLine,
        );
      }
    }
  }

  /// Widens [column] for [number], as far as there is room. Gives whether there
  /// was any.
  bool _widen(int column, NumberNeedsRoom number) {
    // With room for a digit or two more, so that numbers that grow do not ask
    // for it again and again.
    final wanted = <int, double>{
      ..._wanted,
      column: _widths[column] + number.missing + number.size,
    };
    final widths = _shared(wanted);
    if (widths[column] < _widths[column] + _leastGain) return false;
    _wanted[column] = wanted[column]!;
    _setWidths(widths);
    return true;
  }

  /// A line along the top belongs to a table with lines all around.
  TableEdge? get _edge => switch (_table.look) {
    PdfTableLook(:final rowLine?, columnLine: _?) => TableEdge(
      rowLine,
      left: _layout.startOf(_tableWidth, _width),
      width: _tableWidth,
    ),
    _ => null,
  };

  double get _tableWidth => _widths.fold(0, _sum);

  static double _sum(double sum, double width) => sum + width;

  LaidBox _place(
    List<LaidBox> cells,
    List<double> widths, {
    required PdfColor? fill,
    required PdfLineStyle? line,
  }) {
    final row = _layout.placeSideBySide(cells, widths, _width, spacing: 0);
    final upright = _table.look.columnLine;
    if (fill == null && line == null && upright == null) return row;
    return LaidFrame(
      row,
      _tableWidth,
      left: _layout.startOf(_tableWidth, _width),
      fill: fill,
      bottom: line,
      uprights: upright == null
          ? const <Upright>[]
          : _uprights(upright, widths),
    );
  }

  /// [line] at both sides of the table, and in the middle between two cells of
  /// these [widths].
  List<Upright> _uprights(PdfLineStyle line, List<double> widths) {
    final uprights = <Upright>[(x: 0, line: line)];
    final fromLeft = _layout.isRightToLeft ? widths.reversed : widths;
    var x = 0.0;
    for (final width in fromLeft.take(widths.length - 1)) {
      x += width;
      uprights.add((x: x - line.width / 2, line: line));
    }
    return uprights..add((x: _tableWidth - line.width, line: line));
  }

  PdfElement _padded(PdfElement cell) => PdfPadding(_table.cellPadding, cell);

  TextLook _headerLookOf(int column) => (
    style: _table.headerStyle ?? _look.style,
    align: _table.columns[column].align,
    mayShrink: true,
  );

  /// [style] is that of the row.
  TextLook _lookOf(int column, {PdfTextStyle? style, bool mayShrink = true}) {
    final own = _table.columns[column];
    return (
      style: style ?? own.style ?? _look.style,
      align: own.align,
      mayShrink: mayShrink,
    );
  }
}
