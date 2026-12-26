import 'dart:math';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reports.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';

void main() {
  final style = PdfReportStyle(
    text: PdfTextStyle(font: PdfFont.parse(vazirmatnRegular), size: 10),
  );
  // Fixed widths, so that the reader tells the cells apart.
  const columns = <PdfReportColumn>[
    PdfReportColumn('Item'),
    PdfReportColumn.amount(
      'Price',
      isSummed: false,
      width: PdfWidth.points(90),
    ),
    PdfReportColumn.amount('Amount', width: PdfWidth.points(140)),
  ];
  const format = PdfPageFormat(500, 400, margins: PdfInsets.all(20));

  PdfReportRow row(String name, int amount, [PdfCurrency? currency]) =>
      PdfReportRow(<String>[
        name,
        '7',
        '$amount',
      ], currency: currency ?? PdfCurrency.iqd);

  PdfReportTotal total(int amount, [PdfCurrency? currency]) =>
      PdfReportTotal(<String>['', '$amount'], currency ?? PdfCurrency.iqd);

  PdfReport reportOf({
    Iterable<PdfReportRow> rows = const <PdfReportRow>[],
    Iterable<PdfReportGroup> groups = const <PdfReportGroup>[],
    List<PdfReportTotal> totals = const <PdfReportTotal>[],
    bool checksTotals = true,
    PdfPageTotals pageTotals = PdfPageTotals.none,
    List<PdfReportColumn> columns = columns,
  }) => PdfReport(
    header: const PdfReportHeader(title: 'Report'),
    columns: columns,
    rows: rows,
    groups: groups,
    totals: totals,
    checksTotals: checksTotals,
    pageTotals: pageTotals,
    style: style,
    words: PdfReportWords.english,
  );

  List<List<String>> linesOf(PdfReport report, [PdfPageFormat? pageFormat]) {
    final bytes = PdfBytes();
    report.write(bytes, format: pageFormat ?? format);
    return <List<String>>[
      for (final page in textsOf(bytes.takeBytes()))
        <String>[
          for (final line in page)
            line.replaceAll(RegExp('[\u2066-\u2069]'), ''),
        ],
    ];
  }

  int amountOf(String text) =>
      int.parse(text.replaceAll(RegExp('[^0-9-]'), ''));

  /// The amount after each [label] on a page.
  List<int> after(List<String> page, String label) => <int>[
    for (final (i, line) in page.indexed)
      if (line == label) amountOf(page[i + 1]),
  ];

  /// The amounts of the rows of a page. Their names are `r` and a number.
  List<int> rowsOn(List<String> page) => <int>[
    for (final (i, line) in page.indexed)
      if (RegExp(r'^r\d+$').hasMatch(line)) amountOf(page[i + 2]),
  ];

  int sum(Iterable<int> amounts) => amounts.fold(0, (a, b) => a + b);

  group('groups', () {
    test('each has its name, rows and subtotal, in order', () {
      final lines = linesOf(
        reportOf(
          rows: <PdfReportRow>[row('opening', 5)],
          groups: <PdfReportGroup>[
            PdfReportGroup(
              'North',
              <PdfReportRow>[row('a', 1), row('b', 2)],
              subtotals: <PdfReportTotal>[total(3)],
            ),
            PdfReportGroup(
              'South',
              <PdfReportRow>[row('c', 4)],
              subtotals: <PdfReportTotal>[total(4)],
            ),
          ],
          totals: <PdfReportTotal>[total(12)],
        ),
      ).single;
      final kept = lines.where(
        const <String>{
          'opening', 'North', 'a', 'b', 'Subtotal', 'South', 'c', 'Total', //
        }.contains,
      );
      expect(kept, <String>[
        'opening', 'North', 'a', 'b', 'Subtotal', 'South', 'c', 'Subtotal', //
        'Total',
      ]);
      expect(after(lines, 'Subtotal'), <int>[3, 4]);
      expect(after(lines, 'Total'), <int>[12]);
    });

    test('the name of a group never stands alone at the end of a page', () {
      for (var before = 0; before < 40; before++) {
        final pages = linesOf(
          reportOf(
            rows: <PdfReportRow>[for (var i = 0; i < before; i++) row('r', 1)],
            groups: <PdfReportGroup>[
              PdfReportGroup('Name', <PdfReportRow>[row('first', 1)]),
            ],
          ),
        );
        final page = pages.singleWhere((page) => page.contains('Name'));
        expect(page, contains('first'), reason: '$before rows before');
      }
    });
  });

  group('a total that is not the sum of its rows', () {
    Matcher throwsTotal(String given, String counted, String? group) => throwsA(
      isA<PdfTotalException>()
          .having((e) => e.given, 'given', given)
          .having((e) => e.counted, 'counted', counted)
          .having((e) => e.column, 'column', 'Amount')
          .having((e) => e.group, 'group', group),
    );

    test('is an error with both numbers', () {
      final report = reportOf(
        rows: <PdfReportRow>[row('a', 1000), row('b', 250)],
        totals: <PdfReportTotal>[total(-1200)],
      );
      expect(
        () => linesOf(report),
        throwsTotal('-1,200 IQD', '1,250 IQD', null),
      );
    });

    test('is found in a group too, and named', () {
      final report = reportOf(
        groups: <PdfReportGroup>[
          PdfReportGroup(
            'North',
            <PdfReportRow>[row('a', 1)],
            subtotals: <PdfReportTotal>[total(2)],
          ),
        ],
      );
      expect(() => linesOf(report), throwsTotal('2 IQD', '1 IQD', 'North'));
    });

    test('is found after many pages', () {
      final report = reportOf(
        rows: <PdfReportRow>[for (var i = 0; i < 500; i++) row('r', 1)],
        totals: <PdfReportTotal>[total(499)],
      );
      expect(() => linesOf(report), throwsTotal('499 IQD', '500 IQD', null));
    });

    test('is counted for each currency on its own', () {
      final rows = <PdfReportRow>[row('a', 5), row('b', 7, PdfCurrency.usd)];
      expect(
        linesOf(
          reportOf(
            rows: rows,
            totals: <PdfReportTotal>[total(5), total(7, PdfCurrency.usd)],
          ),
        ),
        hasLength(1),
      );
      expect(
        () => linesOf(
          reportOf(
            rows: rows,
            totals: <PdfReportTotal>[total(12, PdfCurrency.usd)],
          ),
        ),
        throwsTotal('12.00 USD', '7.00 USD', null),
      );
    });

    test('is written when the check is off, and other lines always are', () {
      final off = reportOf(
        rows: <PdfReportRow>[row('a', 1)],
        totals: <PdfReportTotal>[total(9)],
        checksTotals: false,
      );
      expect(after(linesOf(off).single, 'Total'), <int>[9]);
      final other = reportOf(
        rows: <PdfReportRow>[row('a', 1)],
        totals: const <PdfReportTotal>[
          PdfReportTotal.line('Left', <String>['', '9'], PdfCurrency.iqd),
          // A column whose sum means nothing.
          PdfReportTotal(<String>['3', '1'], PdfCurrency.iqd),
        ],
      );
      expect(after(linesOf(other).single, 'Left'), <int>[9]);
    });
  });

  test('the style says how much room is above each kind of total', () {
    PdfReport styled(PdfReportStyle style) => PdfReport(
      header: const PdfReportHeader(title: 'Report'),
      columns: columns,
      groups: <PdfReportGroup>[
        for (final name in <String>['A', 'B'])
          PdfReportGroup(
            name,
            <PdfReportRow>[row('r1', 1)],
            subtotals: <PdfReportTotal>[total(1)],
          ),
      ],
      totals: <PdfReportTotal>[total(2)],
      style: style,
      words: PdfReportWords.english,
    );
    double gapAbove(String label, PdfReportStyle style) {
      final bytes = PdfBytes();
      styled(style).write(bytes);
      final lines = readPdf(bytes.takeBytes()).pages.single.lines;
      final at = lines.lastIndexWhere((line) => line.text == label);
      final baseline = lines[at].baseline;
      final above = lines.lastWhere((line) => line.baseline > baseline + 1);
      return above.baseline - baseline;
    }

    final none = style.copyWith(groupSpace: 0, subtotalSpace: 0, totalSpace: 0);
    final some = style.copyWith(
      groupSpace: 5,
      subtotalSpace: 7,
      totalSpace: 20,
    );
    for (final (label, wanted) in const <(String, double)>[
      ('B', 5),
      ('Subtotal', 7),
      ('Total', 20),
    ]) {
      expect(
        gapAbove(label, some) - gapAbove(label, none),
        closeTo(wanted, 0.02),
        reason: label,
      );
    }
  });

  group('totals of the pages', () {
    test('add up to the rows on each page, at any height', () {
      final random = Random(5);
      for (var round = 0; round < 60; round++) {
        final amounts = <int>[
          for (var i = 0; i < random.nextInt(90); i++)
            random.nextInt(2000000) - 500000,
        ];
        final cut = amounts.isEmpty ? 0 : random.nextInt(amounts.length);
        final rows = <PdfReportRow>[
          for (final (i, amount) in amounts.indexed) row('r$i', amount),
        ];
        final page = PdfPageFormat(
          500,
          260 + random.nextInt(300).toDouble(),
          margins: const PdfInsets.all(20),
        );
        for (final kind in PdfPageTotals.values) {
          final pages = linesOf(
            reportOf(
              rows: rows.take(cut),
              groups: <PdfReportGroup>[PdfReportGroup('G', rows.skip(cut))],
              totals: <PdfReportTotal>[total(sum(amounts))],
              pageTotals: kind,
            ),
            page,
          );
          expect(pages.expand(rowsOn), amounts);
          expect(after(pages.last, 'Total'), <int>[sum(amounts)]);
          // A last page may have the total alone.
          final lastWithRows = pages.lastIndexWhere(
            (page) => rowsOn(page).isNotEmpty,
          );
          var soFar = 0;
          for (final (i, page) in pages.indexed) {
            final here = sum(rowsOn(page));
            final reason = 'round $round, $kind, page $i of ${pages.length}';
            final isMiddle = i < lastWithRows;
            expect(
              after(page, 'Page total'),
              kind == PdfPageTotals.ofPage &&
                      rowsOn(page).isNotEmpty &&
                      lastWithRows > 0
                  ? <int>[here]
                  : isEmpty,
              reason: reason,
            );
            final isCarried = kind == PdfPageTotals.carriedForward;
            expect(
              after(page, 'Brought forward'),
              isCarried && i > 0 && i <= lastWithRows && soFar != 0
                  ? <int>[soFar]
                  : isEmpty,
              reason: reason,
            );
            soFar += here;
            expect(
              after(page, 'Carried forward'),
              isCarried && isMiddle && soFar != 0 ? <int>[soFar] : isEmpty,
              reason: reason,
            );
          }
        }
      }
    });

    test('there is one for each currency, and none for prices', () {
      final pages = linesOf(
        reportOf(
          rows: <PdfReportRow>[
            for (var i = 0; i < 40; i++)
              row('r$i', 1, i.isEven ? PdfCurrency.iqd : PdfCurrency.usd),
          ],
          pageTotals: PdfPageTotals.carriedForward,
        ),
      );
      expect(pages.length, greaterThan(1));
      final at = pages.first.indexOf('Carried forward');
      expect(pages.first[at + 1], endsWith('IQD'));
      expect(pages.first[at + 2], 'Carried forward');
      expect(pages.first[at + 3], endsWith('USD'));
    });

    test('columns widen for a sum, with no number cut or drawn smaller', () {
      final pages = linesOf(
        reportOf(
          columns: const <PdfReportColumn>[
            PdfReportColumn('Item'),
            PdfReportColumn.amount('Amount'),
          ],
          rows: <PdfReportRow>[
            for (var i = 0; i < 300; i++)
              PdfReportRow(<String>[
                'r$i',
                i < 150 ? '1' : '999999999999',
              ], currency: PdfCurrency.iqd),
          ],
          pageTotals: PdfPageTotals.carriedForward,
        ),
      );
      expect(
        pages.last[pages.last.indexOf('Brought forward') + 1],
        matches(r'^1\d\d,(\d{3},){3}\d{3} IQD$'),
      );
      final names = pages
          .expand((page) => page)
          .where(RegExp(r'^r\d+$').hasMatch);
      expect(names, <String>[for (var i = 0; i < 300; i++) 'r$i']);
    });

    test('a row higher than a page is divided, and counted once', () {
      final pages = linesOf(
        reportOf(
          rows: <PdfReportRow>[
            row('r0', 5),
            row(<String>[for (var i = 0; i < 60; i++) 'line $i'].join('\n'), 7),
            row('r1', 11),
          ],
          totals: <PdfReportTotal>[total(23)],
          pageTotals: PdfPageTotals.carriedForward,
        ),
      );
      expect(pages.length, greaterThan(2));
      final lines = pages.expand((page) => page);
      expect(lines.where((line) => line.startsWith('line ')), <String>[
        for (var i = 0; i < 60; i++) 'line $i',
      ]);
      expect(after(pages.last, 'Brought forward'), <int>[12]);
    });
  });
}
