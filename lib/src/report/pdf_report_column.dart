import '../layout/pdf_element.dart';
import '../layout/pdf_text_style.dart';
import 'kept_order.dart';
import 'pdf_amount.dart';

/// What the cells of a column hold.
enum PdfReportCells { texts, numbers, amounts }

/// A column of the table of a report.
final class PdfReportColumn {
  /// A column of texts, which takes a share of the room.
  const PdfReportColumn(
    this.title, {
    this.width = const PdfWidth.share(1),
    this.align = PdfTextAlign.start,
  }) : cells = PdfReportCells.texts,
       currency = null,
       isSummed = false;

  /// A column of numbers that are no amounts, such as quantities. The app gives
  /// `1250.5`, and the report writes `1,250.5`.
  const PdfReportColumn.number(
    this.title, {
    this.width = const PdfWidth.fit(),
    this.align,
  }) : cells = PdfReportCells.numbers,
       currency = null,
       isSummed = false;

  /// A column of amounts. The app gives them as `1250000`, and the report writes
  /// `1,250,000`, with the decimals of the [currency].
  ///
  /// Without a [currency], each row names its own.
  const PdfReportColumn.amount(
    this.title, {
    this.currency,
    this.isSummed = true,
    this.width = const PdfWidth.fit(),
    this.align,
  }) : cells = PdfReportCells.amounts;

  final String title;
  final PdfReportCells cells;
  final PdfCurrency? currency;

  /// Whether the sum of the column means anything. It does not for the price of
  /// a piece or the balance after each row: these are not checked and have no
  /// totals of the page.
  final bool isSummed;
  final PdfWidth width;

  /// When it is `null`, numbers and amounts stand at the right in every
  /// direction, so that their ones are below each other.
  final PdfTextAlign? align;
}

/// What the table of a report asks of its columns. It is not exported.
extension ReportCells on PdfReportColumn {
  PdfTextAlign alignIn(PdfTextDirection direction) =>
      align ??
      (direction == PdfTextDirection.rightToLeft
          ? PdfTextAlign.start
          : PdfTextAlign.end);

  /// What stands in a cell for the [given] text. An empty one stays empty.
  String cellText(String given, PdfCurrency? rowCurrency) {
    if (cells == PdfReportCells.texts) return keptOrder(given);
    if (given.isEmpty) return given;
    if (cells == PdfReportCells.numbers) return numberText(given);
    final amount = amountOf(given, rowCurrency);
    // The sign tells rows of several currencies apart.
    return rowCurrency == null ? amount.text : amount.withSign;
  }

  /// The amount that is [given] in a cell of an amount column.
  PdfAmount amountOf(String given, PdfCurrency? rowCurrency) {
    final used = rowCurrency ?? currency;
    if (used != null) return PdfAmount(given, used);
    throw ArgumentError.value(
      title,
      'currency',
      'must be given by the column or by each row',
    );
  }
}

/// A row of the table of a report.
final class PdfReportRow {
  /// One text for each column. A [currency] is that of all amounts of the row,
  /// in place of that of their column, and its sign stands after each.
  const PdfReportRow(this.cells, {this.currency});

  final List<String> cells;
  final PdfCurrency? currency;
}
