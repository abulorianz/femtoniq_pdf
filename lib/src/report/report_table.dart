import '../errors/pdf_amount_exception.dart';
import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_text_style.dart';
import 'amount_sums.dart';
import 'kept_order.dart';
import 'page_totals.dart';
import 'pdf_amount.dart';
import 'pdf_report.dart';
import 'pdf_report_column.dart';
import 'pdf_report_group.dart';
import 'pdf_report_total.dart';

/// Makes the table of a report, once.
final class ReportTable {
  ReportTable(this._report)
    : _pageTotals = _report.pageTotals == PdfPageTotals.none
          ? null
          : PageTotals(
              _report.pageTotals,
              _report.columns.length,
              _report.style,
              _report.words,
            );

  final PdfReport _report;
  final PageTotals? _pageTotals;
  final AmountSums _all = AmountSums();

  /// How many rows of the table are made.
  var _count = 0;

  List<PdfReportColumn> get _columns => _report.columns;

  PdfTable make() => PdfTable.styled(
    columns: <PdfTableColumn>[
      for (final column in _columns)
        PdfTableColumn(
          width: column.width,
          align: column.alignIn(_report.words.direction),
          style: _report.style.text,
        ),
    ],
    header: <PdfElement>[
      for (final column in _columns) PdfText(keptOrder(column.title)),
    ],
    headerStyle: _report.style.strong,
    rows: _rows(),
    foot: <PdfTableRow>[
      for (final (i, total) in _report.totals.indexed)
        _totalRow(
          total,
          _report.words.total,
          _report.style.totalFill,
          i == 0 ? _report.style.totalSpace : 0,
        ),
    ],
    pageRows: _pageTotals,
    look: _report.style.look,
    cellPadding: _report.style.cellPadding,
  );

  Iterable<PdfTableRow> _rows() sync* {
    for (final row in _report.rows) {
      yield _rowOf(row, _all);
    }
    for (final group in _report.groups) {
      yield* _rowsOfGroup(group);
    }
    _check(_report.totals, _all);
  }

  Iterable<PdfTableRow> _rowsOfGroup(PdfReportGroup group) sync* {
    final style = _report.style;
    _count++;
    yield PdfTableRow(
      <PdfElement>[PdfText(keptOrder(group.name), align: PdfTextAlign.start)],
      spans: <int>[_columns.length],
      style: style.strong,
      fill: style.groupFill,
      staysWithNext: true,
      spaceAbove: style.groupSpace,
    );
    final sums = AmountSums();
    for (final row in group.rows) {
      yield _rowOf(row, sums);
    }
    _check(group.subtotals, sums, group: group.name);
    sums.byCurrency.forEach(_all.addAll);
    for (final (i, total) in group.subtotals.indexed) {
      _count++;
      yield _totalRow(
        total,
        _report.words.subtotal,
        style.groupFill,
        i == 0 ? style.subtotalSpace : 0,
      );
    }
  }

  PdfTableRow _rowOf(PdfReportRow row, AmountSums sums) {
    final PdfReportRow(:cells, :currency) = row;
    if (cells.length != _columns.length) {
      throw ArgumentError.value(
        cells.length,
        'cells',
        'must have one text for each of the ${_columns.length} columns',
      );
    }
    final amounts = <int, PdfAmount>{
      for (final (i, column) in _columns.indexed)
        if (column.isSummed && cells[i].isNotEmpty)
          i: column.amountOf(cells[i], currency),
    };
    sums.addAll(amounts);
    _pageTotals?.add(_count++, amounts);
    return PdfTableRow(<PdfElement>[
      for (final (i, column) in _columns.indexed)
        PdfText(
          column.cellText(cells[i], currency),
          isWhole: column.cells != PdfReportCells.texts,
        ),
    ]);
  }

  PdfTableRow _totalRow(
    PdfReportTotal total,
    String name,
    PdfColor fill,
    double space,
  ) {
    final PdfReportTotal(:label, :isMain) = total;
    return amountsRow(
      total.amountsIn(_columns),
      _columns.length,
      label: label ?? name,
      style: isMain ? _report.style.strong : _report.style.text,
      fill: isMain ? fill : PdfColor.white,
      spaceAbove: space,
    );
  }

  void _check(List<PdfReportTotal> totals, AmountSums sums, {String? group}) {
    if (!_report.checksTotals) return;
    for (final total in totals.where((total) => total.isMain)) {
      for (final MapEntry(key: i, value: given)
          in total.amountsIn(_columns).entries) {
        final counted = sums.of(i, total.currency);
        if (!_columns[i].isSummed || given == counted) continue;
        throw PdfTotalException(
          given: _plain(given),
          counted: _plain(counted),
          column: _columns[i].title,
          group: group,
        );
      }
    }
  }

  /// Without the marks that keep a minus at its place.
  static String _plain(PdfAmount amount) =>
      amount.withSign.replaceAll(RegExp('[\u2066\u2069]'), '');
}
