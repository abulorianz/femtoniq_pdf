import 'dart:io';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reports.dart';

/// Writes the same report from right to left and from left to right, into
/// `build/`:
///
///     dart run example/report.dart
void main() {
  Directory('build').createSync();
  _write('build/report_ar.pdf', _arabic());
  _write('build/report_en.pdf', _english());
}

void _write(String path, PdfReport report) {
  final bytes = PdfBytes();
  report.write(bytes);
  File(path).writeAsBytesSync(bytes.takeBytes());
  stdout.writeln('$path: ${File(path).lengthSync()} bytes');
}

PdfFont _read(String name) =>
    PdfFont.parse(File('test/fonts/$name.ttf').readAsBytesSync());

final PdfReportStyle _style = PdfReportStyle(
  text: PdfTextStyle(font: _read('Vazirmatn-Regular'), size: 10),
  strong: PdfTextStyle(font: _read('Vazirmatn-Bold'), size: 10),
);

final PdfImage _logo = PdfImage.parse(
  File('example/logo.png').readAsBytesSync(),
);

/// The amounts are what an app keeps: exact, with no commas.
const List<(String, String, String, String)> _items =
    <(String, String, String, String)>[
      ('شاشة 27 بوصة', 'Monitor, 27 inch', '4', '325000'),
      ('لوحة مفاتيح عربية', 'Arabic keyboard', '12', '18500'),
      ('طابعة ليزر HP', 'HP laser printer', '2', '410000'),
      ('ورق A4، كارتون', 'A4 paper, box', '30', '24750'),
    ];

List<PdfReportRow> _rows({required bool isArabic}) => <PdfReportRow>[
  for (final (i, (arabic, english, count, price)) in _items.indexed)
    PdfReportRow(<String>[
      '${i + 1}',
      isArabic ? arabic : english,
      count,
      price,
      '${BigInt.parse(count) * BigInt.parse(price)}',
    ]),
];

PdfReport _arabic() => PdfReport(
  header: PdfReportHeader(
    title: 'فاتورة بيع',
    company: 'ABC للتجارة العامة',
    companyDetails: const <String>['بغداد، شارع 14', '+964 770 123 4567'],
    logo: _logo,
    details: const <PdfReportDetail>[
      PdfReportDetail('رقم الفاتورة', 'INV-1024'),
      PdfReportDetail('التاريخ', '2026/12/25'),
      PdfReportDetail('الزبون', 'مكتبة النور'),
      PdfReportDetail('طريقة الدفع', 'آجل'),
    ],
  ),
  columns: const <PdfReportColumn>[
    PdfReportColumn('ت', width: PdfWidth.fit()),
    PdfReportColumn('المادة'),
    PdfReportColumn.number('الكمية'),
    PdfReportColumn.amount('السعر', currency: PdfCurrency.iqd, isSummed: false),
    PdfReportColumn.amount('المبلغ', currency: PdfCurrency.iqd),
  ],
  rows: _rows(isArabic: true),
  totals: const <PdfReportTotal>[
    PdfReportTotal(<String>['', '3084500'], PdfCurrency.iqd),
    PdfReportTotal.line('الخصم', <String>['', '-84500'], PdfCurrency.iqd),
    PdfReportTotal.line('الصافي', <String>['', '3000000'], PdfCurrency.iqd),
  ],
  notes: const <String>['البضاعة المباعة ترد خلال 7 أيام مع هذه الفاتورة.'],
  style: _style,
  words: PdfReportWords.arabic,
);

PdfReport _english() => PdfReport(
  header: PdfReportHeader(
    title: 'Sales invoice',
    company: 'ABC General Trading',
    companyDetails: const <String>['14 Street, Baghdad', '+964 770 123 4567'],
    logo: _logo,
    details: const <PdfReportDetail>[
      PdfReportDetail('Invoice number', 'INV-1024'),
      PdfReportDetail('Date', '2026/12/25'),
      PdfReportDetail('Customer', 'Al-Noor Bookshop'),
      PdfReportDetail('Payment', 'On credit'),
    ],
  ),
  columns: const <PdfReportColumn>[
    PdfReportColumn('No.', width: PdfWidth.fit()),
    PdfReportColumn('Item'),
    PdfReportColumn.number('Quantity'),
    PdfReportColumn.amount('Price', currency: PdfCurrency.iqd, isSummed: false),
    PdfReportColumn.amount('Amount', currency: PdfCurrency.iqd),
  ],
  rows: _rows(isArabic: false),
  totals: const <PdfReportTotal>[
    PdfReportTotal(<String>['', '3084500'], PdfCurrency.iqd),
    PdfReportTotal.line('Discount', <String>['', '-84500'], PdfCurrency.iqd),
    PdfReportTotal.line('Net', <String>['', '3000000'], PdfCurrency.iqd),
  ],
  notes: const <String>[
    'Goods can be returned within 7 days with this invoice.',
  ],
  style: _style,
  words: PdfReportWords.english,
);
