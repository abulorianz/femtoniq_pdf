/// Reports such as invoices and account statements, with exact amounts.
///
/// Start with a `PdfReport`. Its parts, such as `PdfReportHeader`, can also
/// stand in a document that an app puts together itself. Fonts, colours and
/// elements come from `package:femtoniq_pdf/femtoniq_pdf.dart`.
library;

export 'src/errors/pdf_amount_exception.dart';
export 'src/report/page_totals.dart' show PdfPageTotals;
export 'src/report/pdf_amount.dart' show PdfAmount, PdfCurrency;
export 'src/report/pdf_report.dart';
export 'src/report/pdf_report_column.dart'
    show PdfReportCells, PdfReportColumn, PdfReportRow;
export 'src/report/pdf_report_group.dart';
export 'src/report/pdf_report_header.dart';
export 'src/report/pdf_report_style.dart';
export 'src/report/pdf_report_total.dart' show PdfReportTotal;
export 'src/report/pdf_report_words.dart';
