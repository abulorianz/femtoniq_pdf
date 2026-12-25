import 'dart:math' show max;

import 'element_layout.dart';
import 'laid_box.dart';
import 'pdf_color.dart';
import 'pdf_element.dart';
import 'pdf_table_look.dart';
import 'share_widths.dart';

/// Lays out a table for a width, row by row.
final class TableLayout {
  TableLayout(this._layout, this._table, this._width, this._look) {
    if (_table.columns.isEmpty) {
      throw ArgumentError.value(0, 'columns', 'must be one or more');
    }
    <PdfLine?>[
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
  late List<double> _widths;
  LaidBox? _header;

  /// Each row as a table of its own, the first one with the header. The header
  /// alone when there are no rows.
  Iterable<LaidTable> layRows() sync* {
    final rows = _checkedRows().iterator;
    final first = <List<PdfElement>>[];
    while (first.length < _measured && rows.moveNext()) {
      first.add(rows.current);
    }
    _measure(first);

    var isFirst = true;
    var count = 0;
    LaidTable next(List<PdfElement> row) {
      final before = _widths;
      final box = _layRow(row, count++);
      final hasWidened = !identical(before, _widths);
      final table = LaidTable(
        _header,
        <LaidBox>[box],
        edge: _edge,
        showsHeader: isFirst || hasWidened,
        startsPage: !isFirst && hasWidened,
      );
      isFirst = false;
      return table;
    }

    for (final row in first) {
      yield next(row);
    }
    first.clear();
    while (rows.moveNext()) {
      yield next(rows.current);
    }
    if (isFirst && _header != null) {
      yield LaidTable(
        _header,
        const <LaidBox>[],
        edge: _edge,
        showsHeader: true,
      );
    }
  }

  /// The table as one box, with the same widths all the way.
  LaidTable layWhole() {
    final rows = _checkedRows().toList();
    _measure(rows.take(_measured).toList());
    while (true) {
      final before = _widths;
      final boxes = <LaidBox>[
        for (final (i, row) in rows.indexed) _layRow(row, i),
      ];
      if (identical(before, _widths)) {
        return LaidTable(_header, boxes, edge: _edge, showsHeader: true);
      }
    }
  }

  /// How wide the table would be with no line broken, by the rows that are
  /// measured.
  double naturalWidth() {
    final rows = _checkedRows().take(_measured).toList();
    return _layout.naturalWidthOf(
      _columnWidths,
      spacing: 0,
      widthOf: (i) => _fitWidth(i, rows),
    );
  }

  List<PdfWidth> get _columnWidths => <PdfWidth>[
    for (final column in _table.columns) column.width,
  ];

  Iterable<List<PdfElement>> _checkedRows() sync* {
    var count = 0;
    for (final row in _table.rows) {
      yield _checked(row, 'row $count');
      count++;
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
  void _measure(List<List<PdfElement>> rows) {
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
          _layout.lay(_padded(cell), widths[i], _lookOf(i, isHeader: true)),
      ],
      fill: _table.look.headerFill,
      line: _table.look.headerLine,
    );
  }

  double _fitWidth(int column, List<List<PdfElement>> rows) {
    final header = _table.header;
    final look = _lookOf(column);
    final padding = _table.cellPadding.horizontal;
    return <double>[
      if (header != null)
        _layout.naturalWidth(
          _padded(_checked(header, 'header')[column]),
          _lookOf(column, isHeader: true),
        ),
      _layout.longestWidth(_table.columns[column].width, look) + padding,
      for (final row in rows) _layout.naturalWidth(_padded(row[column]), look),
    ].fold(0, max);
  }

  /// Lays out the row number [index], and widens the columns for a number that needs it.
  LaidBox _layRow(List<PdfElement> row, int index) {
    // The columns that cannot be as wide as this row asks for.
    final full = <int>{};
    while (true) {
      final boxes = <LaidBox>[];
      for (final (i, cell) in row.indexed) {
        final canWiden = _wanted.containsKey(i) && !full.contains(i);
        try {
          boxes.add(
            _layout.lay(
              _padded(cell),
              _widths[i],
              _lookOf(i, mayShrink: !canWiden),
            ),
          );
        } on NumberNeedsRoom catch (number) {
          if (!_widen(i, number)) full.add(i);
          break;
        }
      }
      if (boxes.length == row.length) {
        return _place(
          boxes,
          fill: index.isOdd ? _table.look.stripeFill : null,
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
  ({PdfLine line, double left, double width})? get _edge =>
      switch (_table.look) {
        PdfTableLook(:final rowLine?, columnLine: _?) => (
          line: rowLine,
          left: _layout.startOf(_tableWidth, _width),
          width: _tableWidth,
        ),
        _ => null,
      };

  double get _tableWidth => _widths.fold(0, (sum, width) => sum + width);

  LaidBox _place(
    List<LaidBox> cells, {
    required PdfColor? fill,
    required PdfLine? line,
  }) {
    final row = _layout.placeSideBySide(cells, _widths, _width, spacing: 0);
    final upright = _table.look.columnLine;
    if (fill == null && line == null && upright == null) return row;
    return LaidFrame(
      row,
      _tableWidth,
      left: _layout.startOf(_tableWidth, _width),
      fill: fill,
      bottom: line,
      uprights: upright == null ? const <Upright>[] : _uprights(upright),
    );
  }

  /// [line] at both sides of the table, and in the middle between two columns.
  List<Upright> _uprights(PdfLine line) {
    final uprights = <Upright>[(x: 0, line: line)];
    final fromLeft = _layout.isRightToLeft ? _widths.reversed : _widths;
    var x = 0.0;
    for (final width in fromLeft.take(_widths.length - 1)) {
      x += width;
      uprights.add((x: x - line.width / 2, line: line));
    }
    return uprights..add((x: _tableWidth - line.width, line: line));
  }

  PdfElement _padded(PdfElement cell) => PdfPadding(_table.cellPadding, cell);

  TextLook _lookOf(int column, {bool isHeader = false, bool mayShrink = true}) {
    final PdfTableColumn(:align, :style) = _table.columns[column];
    return (
      style: (isHeader ? _table.headerStyle : style) ?? _look.style,
      align: align,
      mayShrink: mayShrink,
    );
  }
}
