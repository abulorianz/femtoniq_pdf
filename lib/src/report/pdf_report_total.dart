import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_text_style.dart';
import 'kept_order.dart';
import 'pdf_amount.dart';
import 'pdf_report_column.dart';
import 'pdf_report_style.dart';
import 'pdf_report_words.dart';

/// A line of amounts below the rows of a report. A report with several
/// currencies has one for each.
final class PdfReportTotal {
  /// The total of the rows. Without a [label], it is called what the words of
  /// the report say.
  ///
  /// [amounts] has one entry for each amount column, in their order. An empty
  /// one, such as below the price of a piece, leaves the place empty.
  const PdfReportTotal(this.amounts, this.currency, {this.label})
    : isMain = true;

  /// Another line, such as a discount or what is left to pay.
  const PdfReportTotal.line(String this.label, this.amounts, this.currency)
    : isMain = false;

  final List<String> amounts;
  final PdfCurrency currency;
  final String? label;

  /// Whether it is a total of the rows, on a ground of its own.
  final bool isMain;

  /// The row of the table with [columns] that shows it. The label takes the
  /// room of all columns before the first amount.
  PdfTableRow toRow(
    List<PdfReportColumn> columns,
    PdfReportStyle style,
    PdfReportWords words,
  ) {
    final places = <int>[
      for (final (i, column) in columns.indexed)
        if (column.cells == PdfReportCells.amounts) i,
    ];
    if (amounts.length != places.length) {
      throw ArgumentError.value(
        amounts.length,
        'amounts',
        'must have one entry for each of the ${places.length} amount columns',
      );
    }
    final byColumn = <int, String>{
      for (final (i, amount) in amounts.indexed)
        if (amount.isNotEmpty) places[i]: PdfAmount(amount, currency).withSign,
    };
    final first = byColumn.keys.firstOrNull;
    if (first == null || first == 0) {
      throw ArgumentError.value(
        amounts,
        'amounts',
        'must have an amount, and a column before it for the label',
      );
    }
    return PdfTableRow(
      <PdfElement>[
        PdfText(keptOrder(label ?? words.total), align: PdfTextAlign.start),
        for (var i = first; i < columns.length; i++) PdfText(byColumn[i] ?? ''),
      ],
      spans: <int>[first, for (var i = first; i < columns.length; i++) 1],
      style: isMain ? style.strong : style.text,
      fill: isMain ? style.totalFill : PdfColor.white,
    );
  }
}
