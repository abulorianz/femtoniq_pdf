import 'pdf_report_column.dart';
import 'pdf_report_total.dart';

/// Rows that belong together below a name, such as the sales to one customer.
final class PdfReportGroup {
  /// [rows] is gone through once and not kept, as those of a report.
  const PdfReportGroup(
    this.name,
    this.rows, {
    this.subtotals = const <PdfReportTotal>[],
  });

  final String name;
  final Iterable<PdfReportRow> rows;

  /// Below the rows, one for each currency. They are checked as the totals of
  /// the report are.
  final List<PdfReportTotal> subtotals;
}
