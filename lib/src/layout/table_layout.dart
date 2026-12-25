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

  final ElementLayout _layout;
  final PdfTable _table;
  final double _width;

  /// For what neither a cell nor its column says.
  final TextLook _look;

  /// Each row as a table of its own, the first one with the header. The header
  /// alone when there are no rows.
  Iterable<LaidTable> layRows() sync* {
    final rows = _table.rows.iterator;
    final first = <List<PdfElement>>[];
    var count = 0;
    List<PdfElement> checked(List<PdfElement> row) {
      final wanted = _table.columns.length;
      if (row.length != wanted) {
        throw ArgumentError.value(
          row.length,
          'row $count',
          'must have one cell for each of the $wanted columns',
        );
      }
      count++;
      return row;
    }

    final isMeasured = _table.columns.any((it) => it.width is PdfFitWidth);
    while (isMeasured && first.length < _measured && rows.moveNext()) {
      first.add(checked(rows.current));
    }
    final widths = _widthsOf(first);
    final header = _table.header;
    final laidHeader = header == null
        ? null
        : _layRow(_checkedHeader(header), widths, isHeader: true);

    var isFirst = true;
    LaidTable next(List<PdfElement> row) {
      final table = LaidTable(laidHeader, <LaidBox>[
        _layRow(row, widths, isHeader: false),
      ], showsHeader: isFirst);
      isFirst = false;
      return table;
    }

    for (final row in first) {
      yield next(row);
    }
    first.clear();
    while (rows.moveNext()) {
      yield next(checked(rows.current));
    }
    if (isFirst && laidHeader != null) {
      yield LaidTable(laidHeader, const <LaidBox>[], showsHeader: true);
    }
  }

  /// How wide the table would be with no line broken, by the rows that are
  /// measured.
  double naturalWidth() {
    final rows = _table.rows.take(_measured).toList();
    return _layout.naturalWidthOf(
      <PdfWidth>[for (final column in _table.columns) column.width],
      spacing: 0,
      widthOf: (i) => _fitWidth(i, rows),
    );
  }

  List<PdfElement> _checkedHeader(List<PdfElement> header) =>
      header.length == _table.columns.length
      ? header
      : throw ArgumentError.value(
          header.length,
          'header',
          'must have one cell for each column',
        );

  List<double> _widthsOf(List<List<PdfElement>> rows) => shareWidths(
    <PdfWidth>[for (final column in _table.columns) column.width],
    _width,
    spacing: 0,
    fitWidthOf: (i) => _fitWidth(i, rows),
  );

  double _fitWidth(int column, List<List<PdfElement>> rows) {
    final header = _table.header;
    var most = header == null
        ? 0.0
        : _layout.naturalWidth(
            _padded(_checkedHeader(header)[column]),
            _lookOf(column, isHeader: true),
          );
    for (final row in rows) {
      final width = _layout.naturalWidth(
        _padded(row[column]),
        _lookOf(column, isHeader: false),
      );
      if (width > most) most = width;
    }
    return most;
  }

  LaidBox _layRow(
    List<PdfElement> cells,
    List<double> widths, {
    required bool isHeader,
  }) => _layout.laySideBySide(
    <PdfElement>[for (final cell in cells) _padded(cell)],
    widths,
    _width,
    spacing: 0,
    lookOf: (column) => _lookOf(column, isHeader: isHeader),
  );

  PdfElement _padded(PdfElement cell) => PdfPadding(_table.cellPadding, cell);

  TextLook _lookOf(int column, {required bool isHeader}) {
    final PdfTableColumn(:align, :style) = _table.columns[column];
    return (
      style: (isHeader ? _table.headerStyle : style) ?? _look.style,
      align: align,
    );
  }
}
