import 'dart:math' show max;

import 'element_layout.dart';
import 'laid_box.dart';
import 'pdf_element.dart';
import 'share_widths.dart';

/// Lays out a table for a width, row by row.
final class TableLayout {
  TableLayout(this._layout, this._table, this._width, this._look) {
    if (_table.columns.isEmpty) {
      throw ArgumentError.value(0, 'columns', 'must be one or more');
    }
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
    LaidTable next(List<PdfElement> row) {
      final before = _widths;
      final box = _layRow(row);
      final hasWidened = !identical(before, _widths);
      final table = LaidTable(
        _header,
        <LaidBox>[box],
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
      yield LaidTable(_header, const <LaidBox>[], showsHeader: true);
    }
  }

  /// The table as one box, with the same widths all the way.
  LaidTable layWhole() {
    final rows = _checkedRows().toList();
    _measure(rows.take(_measured).toList());
    while (true) {
      final before = _widths;
      final boxes = <LaidBox>[for (final row in rows) _layRow(row)];
      if (identical(before, _widths)) {
        return LaidTable(_header, boxes, showsHeader: true);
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
    _header = _place(<LaidBox>[
      for (final (i, cell) in _checked(header, 'header').indexed)
        _layout.lay(_padded(cell), widths[i], _lookOf(i, isHeader: true)),
    ]);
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

  /// Lays out a row, and widens the columns for a number that needs it.
  LaidBox _layRow(List<PdfElement> row) {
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
      if (boxes.length == row.length) return _place(boxes);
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

  LaidBox _place(List<LaidBox> cells) =>
      _layout.placeSideBySide(cells, _widths, _width, spacing: 0);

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
