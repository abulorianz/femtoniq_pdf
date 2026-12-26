import '../document/page_ends.dart';
import '../document/pdf_document_writer.dart';
import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_page_format.dart';
import '../layout/pdf_text_style.dart';
import 'kept_order.dart';
import 'page_totals.dart';
import 'pdf_report_column.dart';
import 'pdf_report_group.dart';
import 'pdf_report_header.dart';
import 'pdf_report_style.dart';
import 'pdf_report_total.dart';
import 'pdf_report_words.dart';
import 'report_table.dart';

/// A report with a header, a table, totals and notes, such as an invoice or an
/// account statement.
///
/// ```dart
/// PdfReport(
///   header: const PdfReportHeader(title: 'فاتورة', company: 'ABC للتجارة'),
///   columns: const [
///     PdfReportColumn('المادة'),
///     PdfReportColumn.amount('المبلغ', currency: PdfCurrency.iqd),
///   ],
///   rows: const [PdfReportRow(['شاشة', '1250000'])],
///   totals: const [PdfReportTotal(['1250000'], PdfCurrency.iqd)],
///   style: PdfReportStyle(text: normal, strong: bold),
///   words: PdfReportWords.arabic,
/// ).write(sink);
/// ```
final class PdfReport {
  /// [rows] and [groups] are gone through once and not kept, so they may come
  /// one by one, from a `sync*` function for example.
  const PdfReport({
    required this.header,
    required this.columns,
    required this.style,
    required this.words,
    this.rows = const <PdfReportRow>[],
    this.groups = const <PdfReportGroup>[],
    this.totals = const <PdfReportTotal>[],
    this.checksTotals = true,
    this.pageTotals = PdfPageTotals.none,
    this.notes = const <String>[],
    this.beforeTable = const <PdfElement>[],
    this.afterTable = const <PdfElement>[],
  });

  final PdfReportHeader header;
  final List<PdfReportColumn> columns;

  /// Rows of no group. They come before the [groups].
  final Iterable<PdfReportRow> rows;
  final Iterable<PdfReportGroup> groups;

  /// Below all rows, one for each currency, and other lines.
  final List<PdfReportTotal> totals;

  /// Whether a total or subtotal that is not the sum of its rows throws a
  /// `PdfTotalException`.
  final bool checksTotals;
  final PdfPageTotals pageTotals;

  /// A paragraph each, below all else.
  final List<String> notes;

  /// Elements of the app between the header and the table.
  final List<PdfElement> beforeTable;

  /// Elements of the app between the table and the notes.
  final List<PdfElement> afterTable;
  final PdfReportStyle style;
  final PdfReportWords words;

  /// Writes the report as a file of its own, and closes the [sink].
  ///
  /// Each page has a [footer] with the name of the company and the number of the
  /// page. Give another one to change it.
  ///
  /// Throws a `PdfAmountException` for a wrong amount, a `PdfTotalException` for
  /// a wrong total, and a `PdfTextException` for a text that cannot be drawn
  /// right. Pages may be written by then, so
  /// the app deletes what the [sink] got.
  void write(
    Sink<List<int>> sink, {
    PdfPageFormat format = PdfPageFormat.a4,
    PdfPageEndBuilder? footer,
  }) {
    final pdf = PdfDocumentWriter(
      sink,
      style: style.text,
      format: format,
      direction: words.direction,
      language: words.language,
      title: header.title,
      footer: footer ?? _footer,
    );
    addTo(pdf);
    pdf.close();
  }

  /// Adds the report to a document of the app, below what is there. The
  /// document should have the direction of the [words].
  void addTo(PdfDocumentWriter pdf) {
    // Totals that are no amounts are found before the first page is written.
    final table = ReportTable(this).make();
    pdf
      ..add(header.toElement(style, words))
      ..add(const PdfSpace(12));
    beforeTable.forEach(pdf.add);
    pdf.add(table);
    afterTable.forEach(pdf.add);
    if (notes.isNotEmpty) {
      pdf
        ..add(const PdfSpace(12))
        ..add(_notes());
    }
  }

  PdfElement _notes() => PdfColumn(<PdfElement>[
    PdfText(words.notes, style: style.strong),
    for (final note in notes) PdfText(keptOrder(note), style: style.text),
  ], spacing: 2);

  PdfElement _footer(PdfPageNumber page) {
    final small = style.text.copyWith(
      size: style.text.size * 0.85,
      color: style.quiet,
    );
    return PdfColumn(<PdfElement>[
      const PdfSpace(6),
      PdfDivider(line: PdfLineStyle(color: style.accent)),
      PdfRow(<PdfElement>[
        PdfText(keptOrder(header.company ?? header.title), style: small),
        PdfText(
          words.page(page.number, page.count),
          style: small,
          align: PdfTextAlign.end,
        ),
      ], spacing: 10),
    ], spacing: 3);
  }
}
