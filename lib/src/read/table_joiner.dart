import 'found_table.dart';
import 'page_tables.dart';
import 'pdf_page_text.dart';

/// Joins tables that go on from one page to the next.
final class TableJoiner {
  TableJoiner(this._pageCount);

  final int _pageCount;
  final List<PdfFoundTable> tables = <PdfFoundTable>[];

  /// The page before, and what is on it above and below its last table.
  ({int page, List<String> above, List<String> below})? _last;

  /// The rows at the top of the table that is still open.
  List<PdfFoundRow> _head = const <PdfFoundRow>[];

  /// Adds the [placed] tables of the next page.
  void add(int page, PdfPageText text, List<PlacedTable> placed) {
    List<String> linesWhere(bool Function(PdfTextLine) isIn) => <String>[
      for (final line in text.lines)
        if (isIn(line) && line.text.trim().isNotEmpty) line.text.trim(),
    ];
    if (placed.isEmpty) {
      _last = null;
      return;
    }
    // Text at the side of a table or in it is neither above nor below.
    final above = linesWhere((line) => line.baseline > placed.first.top);
    final below = linesWhere((line) => line.top < placed.last.bottom + 1);
    final last = _last;
    final isMore =
        last != null &&
        last.page == page - 1 &&
        _isSameTable(tables.last, placed.first.table) &&
        _isOnlyPageEnds(last, page, above, below);
    for (final (i, entry) in placed.indexed) {
      if (i == 0 && isMore) {
        _continue(entry.table);
      } else {
        tables.add(entry.table);
        _head = entry.table.rows;
      }
    }
    _last = (page: page, above: above, below: below);
  }

  void _continue(PdfFoundTable more) {
    final repeated = _repeatedIn(more);
    final table = tables.removeLast();
    tables.add(
      PdfFoundTable(
        rows: <PdfFoundRow>[...table.rows, ...more.rows.skip(repeated)],
        columnCount: table.columnCount,
        isRightToLeft: table.isRightToLeft,
      ),
    );
  }

  /// How many rows at the top of [more] are the headings again. There is more
  /// than them.
  int _repeatedIn(PdfFoundTable more) {
    var repeated = 0;
    while (repeated < more.rows.length - 1 &&
        repeated < _head.length &&
        repeated < 5 &&
        _isSameRow(more.rows[repeated], _head[repeated])) {
      repeated++;
    }
    return repeated;
  }

  static bool _isSameRow(PdfFoundRow a, PdfFoundRow b) =>
      a.cells.length == b.cells.length &&
      a.cells.any((cell) => cell.text.isNotEmpty) &&
      a.cells.indexed.every(
        (entry) =>
            entry.$2.text == b.cells[entry.$1].text &&
            entry.$2.columnSpan == b.cells[entry.$1].columnSpan,
      );

  bool _isSameTable(PdfFoundTable a, PdfFoundTable b) {
    if (a.columnCount != b.columnCount) return false;
    // Some programs widen a column on the way, under the same headings.
    if (_repeatedIn(b) > 0) return true;
    final (first, second) = (_sidesOf(a), _sidesOf(b));
    final isLined = !_isAligned(a) && !_isAligned(b);
    if (_isAligned(a) != _isAligned(b)) return false;
    // Without lines, a column is only as wide as what is in it.
    final near = isLined ? 3.0 : 30.0;
    return first.keys.every(
      (column) =>
          second[column] == null ||
          (first[column]! - second[column]!).abs() <= near,
    );
  }

  static bool _isAligned(PdfFoundTable table) => table.rows.first.cells.any(
    (cell) => cell.doubts.contains(PdfCellDoubt.noLines),
  );

  /// The middle of each column.
  static Map<int, double> _sidesOf(PdfFoundTable table) => <int, double>{
    for (final row in table.rows)
      for (final cell in row.cells)
        if (cell.columnSpan == 1) cell.column: (cell.left + cell.right) / 2,
  };

  /// Whether nothing but the header and footer of the pages stands between the
  /// two tables: a new title or name says that another table starts.
  bool _isOnlyPageEnds(
    ({int page, List<String> above, List<String> below}) last,
    int page,
    List<String> above,
    List<String> below,
  ) {
    final before = <String>[
      for (final line in <String>[...last.above, ...last.below])
        _withoutPage(line, last.page),
    ];
    final after = <String>[
      for (final line in <String>[...above, ...below]) _withoutPage(line, page),
    ];
    final others =
        last.below
            .where((line) => !after.contains(_withoutPage(line, last.page)))
            .length +
        above
            .where((line) => !before.contains(_withoutPage(line, page)))
            .length;
    // One more, such as a sum that is carried over.
    return others <= 1;
  }

  static final RegExp _number = RegExp(r'\d+');

  /// [line] with a mark where the number of its page is. The number of all
  /// pages, as in `2 / 2`, comes after it.
  String _withoutPage(String line, int page) => line.replaceFirstMapped(
    _number,
    (match) => switch (int.tryParse(match[0]!)) {
      final number? when number == page + 1 && number <= _pageCount => '#',
      _ => match[0]!,
    },
  );
}
