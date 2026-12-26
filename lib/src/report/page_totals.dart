import '../layout/pdf_element.dart';
import 'amount_sums.dart';
import 'pdf_amount.dart';
import 'pdf_report_style.dart';
import 'pdf_report_total.dart';
import 'pdf_report_words.dart';

/// Which totals a report shows where a page ends in the middle of its table. A
/// report on one page has none.
enum PdfPageTotals {
  none,

  /// The sum of the rows on each page, at its end.
  ofPage,

  /// The sum of all rows so far, at the end of each page and again at the top of
  /// the next, as in an account statement.
  carriedForward,
}

/// Keeps the amounts of the rows on a page, to write its totals.
final class PageTotals implements PdfTablePageRows {
  PageTotals(this._kind, this._columnCount, this._style, this._words);

  final PdfPageTotals _kind;
  final int _columnCount;
  final PdfReportStyle _style;
  final PdfReportWords _words;

  /// The sums of the pages before.
  final AmountSums _before = AmountSums();

  /// The amounts of the rows from this page on, by the number of the row.
  final Map<int, Map<int, PdfAmount>> _rows = <int, Map<int, PdfAmount>>{};

  void add(int row, Map<int, PdfAmount> amounts) {
    if (amounts.isNotEmpty) _rows[row] = amounts;
  }

  @override
  List<PdfTableRow> atEnd(int first, int last, {required bool isLastPage}) {
    if (_kind == PdfPageTotals.ofPage) {
      if (isLastPage && first == 0) return const <PdfTableRow>[];
      return _rowsOf(
        _sumsUpTo(last, from: first),
        _words.pageTotal,
        space: _style.pageTotalSpace,
      );
    }
    if (isLastPage) return const <PdfTableRow>[];
    return _rowsOf(
      _sumsUpTo(last),
      _words.carriedForward,
      space: _style.pageTotalSpace,
    );
  }

  @override
  List<PdfTableRow> atStart(int first) {
    while (_rows.isNotEmpty && _rows.keys.first < first) {
      _before.addAll(_rows.remove(_rows.keys.first)!);
    }
    return _kind == PdfPageTotals.ofPage
        ? const <PdfTableRow>[]
        : _rowsOf(_before, _words.broughtForward);
  }

  AmountSums _sumsUpTo(int last, {int? from}) {
    final sums = AmountSums();
    if (from == null) _before.byCurrency.forEach(sums.addAll);
    for (final MapEntry(key: row, value: amounts) in _rows.entries) {
      if (row > last) break;
      if (from == null || row >= from) sums.addAll(amounts);
    }
    return sums;
  }

  List<PdfTableRow> _rowsOf(
    AmountSums sums,
    String label, {
    double space = 0,
  }) => <PdfTableRow>[
    for (final (i, amounts) in sums.byCurrency.indexed)
      amountsRow(
        amounts,
        _columnCount,
        label: label,
        style: _style.strong,
        fill: _style.pageTotalFill,
        spaceAbove: i == 0 ? space : 0,
      ),
  ];
}
