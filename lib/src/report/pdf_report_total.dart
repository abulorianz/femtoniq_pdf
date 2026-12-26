import 'dart:math' show min;

import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_text_style.dart';
import 'kept_order.dart';
import 'pdf_amount.dart';
import 'pdf_report_column.dart';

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

  /// Whether it is a total of the rows, on a ground of its own. The report
  /// checks these.
  final bool isMain;
}

/// What the table of a report asks of its totals. It is not exported.
extension ReportTotalCells on PdfReportTotal {
  /// The [amounts] by the number of their column in [columns].
  Map<int, PdfAmount> amountsIn(List<PdfReportColumn> columns) {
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
    return <int, PdfAmount>{
      for (final (i, amount) in amounts.indexed)
        if (amount.isNotEmpty) places[i]: PdfAmount(amount, currency),
    };
  }
}

/// A row of [amounts] by the number of their column, of [count] columns. The
/// [label] takes the room of all columns before the first amount.
PdfTableRow amountsRow(
  Map<int, PdfAmount> amounts,
  int count, {
  required String label,
  required PdfTextStyle style,
  required PdfColor fill,
  double spaceAbove = 0,
}) {
  final first = amounts.keys.fold(count, min);
  if (first == count || first == 0) {
    throw ArgumentError.value(
      amounts.values.join(', '),
      'amounts',
      'must have an amount, and a column before it for the label',
    );
  }
  return PdfTableRow(
    <PdfElement>[
      PdfText(keptOrder(label), align: PdfTextAlign.start),
      for (var i = first; i < count; i++)
        PdfText(amounts[i]?.withSign ?? '', isWhole: true),
    ],
    spans: <int>[first, for (var i = first; i < count; i++) 1],
    style: style,
    fill: fill,
    spaceAbove: spaceAbove,
  );
}
