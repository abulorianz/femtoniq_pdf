import 'dart:typed_data';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reports.dart';
import 'package:femtoniq_pdf/src/report/kept_order.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_bold.dart';
import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';

void main() {
  final style = PdfReportStyle(
    text: PdfTextStyle(font: PdfFont.parse(vazirmatnRegular), size: 10),
    strong: PdfTextStyle(font: PdfFont.parse(vazirmatnBold), size: 10),
  );
  const columns = <PdfReportColumn>[
    PdfReportColumn('Item'),
    PdfReportColumn.number('Count'),
    PdfReportColumn.amount('Price', currency: PdfCurrency.iqd),
    PdfReportColumn.amount('Amount', currency: PdfCurrency.iqd),
  ];

  PdfReport reportOf({
    PdfReportHeader header = const PdfReportHeader(title: 'Invoice'),
    List<PdfReportColumn> columns = columns,
    Iterable<PdfReportRow> rows = const <PdfReportRow>[],
    List<PdfReportTotal> totals = const <PdfReportTotal>[],
    List<String> notes = const <String>[],
    PdfReportWords words = PdfReportWords.english,
  }) => PdfReport(
    header: header,
    columns: columns,
    rows: rows,
    totals: totals,
    notes: notes,
    style: style,
    words: words,
  );

  Uint8List bytesOf(PdfReport report) {
    final bytes = PdfBytes();
    report.write(bytes);
    return bytes.takeBytes();
  }

  /// All texts, without the marks that keep the order of a line.
  String textOf(PdfReport report) => textsOf(
    bytesOf(report),
  ).expand((page) => page).join('\n').replaceAll(RegExp('[\u2066-\u2069]'), '');

  test('a report shows all of its parts, in order', () {
    final text = textOf(
      reportOf(
        header: const PdfReportHeader(
          title: 'Invoice',
          company: 'ABC Trading',
          companyDetails: <String>['Baghdad'],
          period: PdfReportPeriod('2026/12/01', '2026/12/31'),
          details: <PdfReportDetail>[PdfReportDetail('Number', 'INV-1024')],
        ),
        rows: const <PdfReportRow>[
          PdfReportRow(<String>['Paper', '1500', '250', '375000']),
        ],
        totals: const <PdfReportTotal>[
          PdfReportTotal(<String>['', '375000'], PdfCurrency.iqd),
          PdfReportTotal.line('Discount', <String>[
            '',
            '-75000',
          ], PdfCurrency.iqd),
        ],
        notes: const <String>['Thank you'],
      ),
    );
    final parts = <String>[
      'ABC Trading', 'Number: INV-1024', 'Item', 'Paper', '1,500', '250', //
      '375,000', 'Total', '375,000 IQD', 'Discount', '-75,000 IQD', 'Notes',
      'Thank you', 'Page 1 of 1',
    ];
    var from = 0;
    for (final part in parts) {
      final at = text.indexOf(part, from);
      expect(at, isNot(-1), reason: '$part in\n$text');
      from = at + part.length;
    }
    expect(text, contains('Invoice'));
    expect(text, contains('From 2026/12/01 to 2026/12/31'));
  });

  test('rows of several currencies show their signs, with a total each', () {
    final text = textOf(
      reportOf(
        columns: const <PdfReportColumn>[
          PdfReportColumn('Day'),
          PdfReportColumn.amount('Amount'),
        ],
        rows: const <PdfReportRow>[
          PdfReportRow(<String>['1', '5000'], currency: PdfCurrency.iqd),
          PdfReportRow(<String>['2', '7.5'], currency: PdfCurrency.usd),
        ],
        totals: const <PdfReportTotal>[
          PdfReportTotal(<String>['5000'], PdfCurrency.iqd),
          PdfReportTotal(<String>['7.5'], PdfCurrency.usd),
        ],
      ),
    );
    expect(RegExp('5,000 IQD').allMatches(text), hasLength(2));
    expect(RegExp('7.50 USD').allMatches(text), hasLength(2));
    expect(RegExp('Total').allMatches(text), hasLength(2));
  });

  test('the words turn the page, and each can be changed', () {
    const wide = <PdfReportColumn>[
      PdfReportColumn('Item'),
      PdfReportColumn.amount(
        'Amount',
        currency: PdfCurrency.iqd,
        width: PdfWidth.points(200),
      ),
    ];
    final report = reportOf(
      columns: wide,
      totals: const <PdfReportTotal>[
        PdfReportTotal(<String>['1'], PdfCurrency.iqd),
      ],
      rows: const <PdfReportRow>[
        PdfReportRow(<String>['x', '1']),
      ],
      words: PdfReportWords.arabic.copyWith(total: 'الإجمالي'),
    );
    final text = textOf(report);
    expect(text, contains('الإجمالي'));
    expect(text, contains('صفحة 1 من 1'));
    double startOf(PdfReport report, String wanted) => readPdf(
      bytesOf(report),
    ).pages.single.lines.firstWhere((line) => line.text == wanted).left;
    expect(startOf(report, 'Item'), greaterThan(startOf(report, 'Amount')));
    final english = reportOf(columns: wide);
    expect(startOf(english, 'Item'), lessThan(startOf(english, 'Amount')));
  });

  test('rows come one by one, and long reports number their pages', () {
    var asked = 0;
    Iterable<PdfReportRow> rows() sync* {
      for (var i = 0; i < 200; i++) {
        asked++;
        yield PdfReportRow(<String>['r$i', '1', '1', '1']);
      }
    }

    final pages = textsOf(bytesOf(reportOf(rows: rows())));
    expect(asked, 200);
    expect(pages.length, greaterThan(3));
    for (final (i, page) in pages.indexed) {
      expect(page, contains('Item'));
      expect(page, contains('Page ${i + 1} of ${pages.length}'));
    }
    final items = pages.expand((page) => page).where((t) => t.startsWith('r'));
    expect(items, <String>[for (var i = 0; i < 200; i++) 'r$i']);
  });

  test('the same report gives the same bytes', () {
    expect(bytesOf(reportOf()), bytesOf(reportOf()));
  });

  test('a report stands in a document of the app', () {
    final bytes = PdfBytes();
    final pdf = PdfDocumentWriter(bytes, style: style.text)
      ..add(PdfText('before'));
    reportOf().addTo(pdf);
    pdf
      ..add(PdfText('after'))
      ..close();
    final lines = textsOf(bytes.takeBytes()).single;
    expect(lines.first, 'before');
    expect(lines.last, 'after');
    expect(lines, contains('Invoice'));
  });

  group('mistakes of the app are errors:', () {
    void expectWrong(String name, PdfReport report) =>
        test(name, () => expect(() => bytesOf(report), throwsArgumentError));
    expectWrong(
      'a row with too few texts',
      reportOf(
        rows: const <PdfReportRow>[
          PdfReportRow(<String>['a']),
        ],
      ),
    );
    expectWrong(
      'an amount without a currency',
      reportOf(
        columns: const <PdfReportColumn>[PdfReportColumn.amount('Amount')],
        rows: const <PdfReportRow>[
          PdfReportRow(<String>['1']),
        ],
      ),
    );
    expectWrong(
      'a total with too few amounts',
      reportOf(
        totals: const <PdfReportTotal>[
          PdfReportTotal(<String>['1'], PdfCurrency.iqd),
        ],
      ),
    );
    expectWrong(
      'a total with no amount',
      reportOf(
        totals: const <PdfReportTotal>[
          PdfReportTotal(<String>['', ''], PdfCurrency.iqd),
        ],
      ),
    );

    test('a wrong total is found before anything is written', () {
      final bytes = PdfBytes();
      final report = reportOf(
        totals: const <PdfReportTotal>[
          PdfReportTotal(<String>['', '1.5'], PdfCurrency.iqd),
        ],
      );
      final pdf = PdfDocumentWriter(bytes, style: style.text);
      expect(() => report.addTo(pdf), throwsA(isA<PdfAmountException>()));
      pdf.close();
      expect(textsOf(bytes.takeBytes()).single, isEmpty);
    });
  });

  test('only lines with signs and no Arabic letter get marks', () {
    expect(keptOrder('INV-1024'), '\u2066INV-1024\u2069');
    expect(keptOrder('+964 770'), '\u2066+964 770\u2069');
    for (final text in <String>[
      '',
      'ABC',
      '1024',
      'رقم INV-1',
      '\u2066-1\u2069',
    ]) {
      expect(keptOrder(text), text);
    }
    expect(keptOrder('ABC-1\nشارع 1-2'), '\u2066ABC-1\u2069\nشارع 1-2');
  });
}
