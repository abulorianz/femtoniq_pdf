import 'dart:io';
import 'dart:typed_data';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reports.dart';
import 'package:femtoniq_xlsx/femtoniq_xlsx.dart';

/// Writes the same sales to a PDF report and to an Excel file, in `build/`.
/// From the folder of femtoniq_pdf:
///
///     dart pub get --directory example/excel
///     dart run example/excel/bin/main.dart
void main() {
  Directory('build').createSync();
  final pdf = PdfBytes();
  _report().write(pdf);
  _save('build/excel_example.pdf', pdf.takeBytes());

  final xlsx = encodeXlsx(<XlsxSheet>[_sheet()]);
  _checkSheet(xlsx);
  _save('build/excel_example.xlsx', xlsx);
}

void _save(String path, List<int> bytes) {
  File(path).writeAsBytesSync(bytes);
  stdout.writeln('$path: ${bytes.length} bytes');
}

// The data, once. Both files take it from here.

const String _title = 'تقرير المبيعات';
const List<String> _columns = <String>['التاريخ', 'الزبون', 'المبلغ'];

typedef _Sale = ({DateTime day, String customer, String amount});

/// Amounts are exact texts, as both packages take them.
final List<_Sale> _sales = <_Sale>[
  (day: DateTime(2026, 12, 1), customer: 'مكتبة النور', amount: '1250000'),
  (day: DateTime(2026, 12, 3), customer: 'أسواق دجلة', amount: '84500'),
  (day: DateTime(2026, 12, 9), customer: 'شركة الرافدين', amount: '2310250'),
  (day: DateTime(2026, 12, 17), customer: 'مكتبة النور', amount: '-150000'),
  (day: DateTime(2026, 12, 24), customer: 'ABC Trading', amount: '675000'),
];

final String _total = _sales
    .fold(BigInt.zero, (sum, sale) => sum + BigInt.parse(sale.amount))
    .toString();

String _dayText(DateTime day) =>
    '${day.year}/${'${day.month}'.padLeft(2, '0')}/'
    '${'${day.day}'.padLeft(2, '0')}';

// The PDF report.

PdfFont _font(String name) =>
    PdfFont.parse(File('test/fonts/$name.ttf').readAsBytesSync());

PdfReport _report() => PdfReport(
  header: const PdfReportHeader(title: _title),
  columns: <PdfReportColumn>[
    PdfReportColumn(_columns[0], width: const PdfWidth.fit()),
    PdfReportColumn(_columns[1]),
    PdfReportColumn.amount(_columns[2], currency: PdfCurrency.iqd),
  ],
  rows: <PdfReportRow>[
    for (final (:day, :customer, :amount) in _sales)
      PdfReportRow(<String>[_dayText(day), customer, amount]),
  ],
  totals: <PdfReportTotal>[
    PdfReportTotal(<String>[_total], PdfCurrency.iqd),
  ],
  style: PdfReportStyle(
    text: PdfTextStyle(font: _font('Vazirmatn-Regular')),
    strong: PdfTextStyle(font: _font('Vazirmatn-Bold')),
  ),
  words: PdfReportWords.arabic,
);

// The Excel file, in the colours of the report.

const XlsxStyle _strong = XlsxStyle(
  font: XlsxFont(bold: true),
  fill: XlsxColor(0xBFE0BF),
);

/// Excel puts a Latin name at the left of its cell.
const XlsxStyle _atRight = XlsxStyle(
  align: XlsxAlign(horizontal: XlsxHorizontal.right),
);
const XlsxFormat _dinars = XlsxFormat.custom('#,##0 "IQD"');

XlsxSheet _sheet() => XlsxSheet(
  name: _title,
  rightToLeft: true,
  columnWidths: const <int>[12, 28, 18],
  freezeRows: 1,
  rowStyles: <int, XlsxStyle>{0: _strong, _sales.length + 1: _strong},
  rows: <List<XlsxCell?>>[
    <XlsxCell?>[for (final column in _columns) XlsxText(column)],
    for (final (:day, :customer, :amount) in _sales)
      <XlsxCell?>[
        XlsxDate(day),
        XlsxText(customer, style: _atRight),
        XlsxNumber(amount, style: const XlsxStyle(format: _dinars)),
      ],
    <XlsxCell?>[
      XlsxText(PdfReportWords.arabic.total),
      // Empty, but it has the ground of its row.
      const XlsxText(''),
      XlsxNumber(
        _total,
        style: XlsxStyle(
          font: _strong.font,
          fill: _strong.fill,
          format: _dinars,
        ),
      ),
    ],
  ],
);

/// Reads the file again: its amounts are those of the data.
void _checkSheet(Uint8List bytes) {
  final amounts = switch (decodeXlsxSheet(bytes)) {
    XlsxReadSuccess(:final value) => <String>[
      for (final row in value.rows.skip(1))
        if (row.last case XlsxNumberValue(:final value)) value,
    ],
    XlsxReadFailure(:final error) => throw StateError('$error'),
  };
  final wanted = <String>[for (final sale in _sales) sale.amount, _total];
  if (amounts.join(' ') != wanted.join(' ')) {
    throw StateError('Excel has $amounts, not $wanted');
  }
}
