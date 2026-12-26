import 'dart:typed_data';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import 'file_maker.dart';
import 'pdf_samples.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);

  List<PdfFoundTable> tablesIn(Uint8List bytes) => switch (openPdf(bytes)) {
    PdfReadSuccess(:final value) => value.readTables().tables,
    final failure => fail('$failure'),
  };

  Iterable<PdfFoundCell> cellsOf(PdfFoundTable table) =>
      table.rows.expand((row) => row.cells);

  /// A file with these texts in Helvetica at 10 points, and these [lines].
  Uint8List drawn(
    List<(double x, double y, String text)> texts, {
    List<(double, double, double, double)> lines =
        const <(double, double, double, double)>[],
  }) => pageOf(
    <String>[
      for (final (x1, y1, x2, y2) in lines) '$x1 $y1 m $x2 $y2 l S',
      for (final (x, y, text) in texts) 'BT /F 10 Tf $x $y Td ($text) Tj ET',
    ].join('\n'),
    resources:
        '/Font <</F <</Type /Font /Subtype /Type1 /BaseFont /Helvetica>>>>',
  );

  /// The lines of a box with two rows and two columns.
  const box = <(double, double, double, double)>[
    (10, 10, 190, 10), (10, 30, 190, 30), (10, 50, 190, 50), //
    (10, 10, 10, 50), (100, 10, 100, 50), (190, 10, 190, 50),
  ];

  /// What `tool/office_samples.ps1` writes into the rows.
  const officeItems = <String>[
    'شاشة 27 بوصة',
    'لوحة مفاتيح عربية',
    'کۆمپیوتەری دەستی',
    'كيبل طويل يستخدم للأجهزة الجديدة مع ضمان سنة كاملة من الوكيل',
    'HP LaserJet 1020',
  ];

  group('a table with lines', () {
    test('of Chrome is one over three pages, with one row of headings', () {
      final [table, merged] = tablesIn(pdfSample('chrome_table'));
      expect(table.isRightToLeft, isTrue);
      expect(table.texts, hasLength(46));
      expect(table.texts.first, <String>['ت', 'المادة', 'الكمية', 'المبلغ']);
      for (var i = 1; i <= 45; i++) {
        final [number, item, quantity, amount] = table.texts[i];
        expect(number, '$i');
        expect(
          item.replaceAll('\n', ' '),
          const <String>[
            'شاشة 27 بوصة',
            'لوحة مفاتيح',
            'كيبل طويل يستخدم للأجهزة الجديدة مع ضمان سنة',
          ][i % 3],
        );
        expect(quantity, '${i * 2}');
        expect(int.parse(amount.replaceAll(',', '')), i * 1250);
      }
      expect(table.rows.map((row) => row.page).toSet(), <int>{0, 1, 2});
      expect(
        cellsOf(table).map((cell) => cell.confidence).toSet(),
        <PdfCellConfidence>{PdfCellConfidence.certain},
      );

      expect(merged.texts, <List<String>>[
        <String>['الفرع', 'المبيعات', ''],
        <String>['', 'نقد', 'آجل'],
        <String>['بغداد', '1,000', '2,000'],
        <String>['البصرة', 'لا يوجد', ''],
      ]);
      final [branch, sales] = merged.rows.first.cells;
      expect((branch.rowSpan, branch.columnSpan), (2, 1));
      expect((sales.rowSpan, sales.columnSpan), (1, 2));
    });

    test('of Word is one over two pages, with a merged cell at its end', () {
      final [table, plain] = tablesIn(pdfSample('word_table'));
      expect(
        <List<String>>[
          for (final row in table.texts)
            <String>[for (final text in row) text.replaceAll('\n', ' ')],
        ],
        <List<String>>[
          <String>['ت', 'المادة', 'الكمية', 'المبلغ'],
          for (var i = 1; i <= 40; i++)
            <String>['$i', officeItems[i % 5], '${i * 2}', '$i,500'],
          <String>['المجموع', '', '', '840,000'],
        ],
      );
      expect(table.rows.last.cells.first.columnSpan, 3);
      expect(table.rows.map((row) => row.page).toSet(), <int>{0, 1});
      expect(
        cellsOf(table).map((cell) => cell.confidence).toSet(),
        <PdfCellConfidence>{PdfCellConfidence.certain},
      );
      // The second one has no lines. Its first row stands alone at the end of
      // the page before, and is only in the text there.
      expect(plain.columnCount, 3);
      expect(plain.rows, hasLength(4));
    });

    test('of Excel is read, with lines and without', () {
      final [table, plain] = tablesIn(pdfSample('excel_table'));
      String amount(int value) => value >= 1000
          ? '${value ~/ 1000},${'${value % 1000}'.padLeft(3, '0')}'
          : '$value';
      expect(table.texts, <List<String>>[
        <String>['ت', 'المادة', 'الكمية', 'المبلغ'],
        for (var i = 1; i <= 60; i++)
          <String>['$i', officeItems[i % 5], '${i * 2}', amount(i * 12500)],
      ]);
      expect(table.rows.map((row) => row.page).toSet(), <int>{0, 1});
      // Without lines some names touch the numbers beside them, with no more
      // than the room of a space between them.
      expect(plain.texts, <List<String>>[
        for (var i = 1; i <= 12; i++)
          <String>[officeItems[i % 5], '$i', '${i * 1250}'],
      ]);
    });

    test('of this package is read back', () {
      final bytes = PdfBytes();
      PdfDocumentWriter(
          bytes,
          style: PdfTextStyle(font: font, size: 10),
          direction: PdfTextDirection.rightToLeft,
        )
        ..add(
          PdfTable.text(
            columns: const <PdfTableColumn>[PdfTableColumn(), PdfTableColumn()],
            header: const <String>['المادة', 'المبلغ'],
            rows: <List<String>>[
              for (var i = 1; i <= 90; i++) <String>['مادة $i', '$i,500 IQD'],
            ],
          ),
        )
        ..close();
      final table = tablesIn(bytes.takeBytes()).single;
      expect(table.texts, <List<String>>[
        <String>['المادة', 'المبلغ'],
        for (var i = 1; i <= 90; i++) <String>['مادة $i', '$i,500 IQD'],
      ]);
      expect(table.rows.last.page, greaterThan(0));
    });

    test('has the place of its cells', () {
      final table = tablesIn(
        drawn(const <(double, double, String)>[
          (15, 35, 'a'), (105, 35, 'b'), (15, 15, 'c'), (105, 15, 'd'), //
        ], lines: box),
      ).single;
      expect(table.texts, <List<String>>[
        <String>['a', 'b'],
        <String>['c', 'd'],
      ]);
      final cell = table.rows.last.cells.last;
      expect(
        (cell.left, cell.right, cell.top, cell.bottom),
        (100, 190, 30, 10),
      );
      expect(cell.confidence, PdfCellConfidence.certain);
    });

    test('keeps a text whole that runs into the next cell, and says so', () {
      final table = tablesIn(pdfSample('reportlab_table')).single;
      expect(table.texts, <List<String>>[
        <String>['Name of a long thing that goes', '5,000'],
        <String>['Monitor', '7,000'],
      ]);
      for (final cell in table.rows.first.cells) {
        expect(cell.confidence, PdfCellConfidence.weak);
        expect(cell.doubts, <PdfCellDoubt>{PdfCellDoubt.crossesLine});
      }
      expect(
        table.rows.last.cells.map((cell) => cell.confidence),
        everyElement(PdfCellConfidence.certain),
      );
    });

    test('with lines between its columns only has its rows', () {
      const lines = <(double, double, double, double)>[
        (10, 10, 190, 10), (10, 80, 190, 80), (10, 95, 190, 95), //
        (10, 10, 10, 95), (100, 10, 100, 95), (190, 10, 190, 95),
      ];
      final table = tablesIn(
        drawn(const <(double, double, String)>[
          (15, 84, 'Item'), (105, 84, 'Price'), //
          (15, 65, 'a'), (105, 65, '1'),
          (15, 45, 'b'), (105, 45, '2'),
          (15, 25, 'c'), (105, 25, '3'), (15, 14, 'more'),
        ], lines: lines),
      ).single;
      expect(table.texts, <List<String>>[
        <String>['Item', 'Price'],
        <String>['a', '1'],
        <String>['b', '2'],
        <String>['c\nmore', '3'],
      ]);
      expect(
        table.rows.first.cells.first.confidence,
        PdfCellConfidence.certain,
      );
      expect(table.rows.last.cells.first.confidence, PdfCellConfidence.likely);
    });

    test('says when its rows may be more', () {
      final last = tablesIn(pdfSample('pdftex_table')).last;
      expect(last.texts, <List<String>>[
        <String>['a', '1'],
        <String>['b\nc', '2\n3'],
      ]);
      expect(last.rows.last.cells.first.doubts, <PdfCellDoubt>{
        PdfCellDoubt.mayBeMoreRows,
      });
    });

    test('is none without texts in two rows and two columns', () {
      expect(
        tablesIn(
          drawn(const <(double, double, String)>[
            (15, 35, 'a'),
            (105, 35, 'b'),
          ], lines: box),
        ),
        isEmpty,
      );
    });

    test('is read on a page that is turned, with its places there', () {
      // The box and its texts, a quarter of a turn to the left.
      final table = tablesIn(
        pageOf(
          <String>[
            '0 1 -1 0 60 0 cm',
            for (final (a, b, c, d) in box) '${a / 2} $b m ${c / 2} $d l S',
            for (final (x, y, text) in const <(double, double, String)>[
              (10, 35, 'a'), (55, 35, 'b'), (10, 15, 'c'), (55, 15, 'd'), //
            ])
              'BT /F 10 Tf $x $y Td ($text) Tj ET',
          ].join('\n'),
          resources:
              '/Font <</F <</Type /Font /Subtype /Type1 '
              '/BaseFont /Helvetica>>>>',
        ),
      ).single;
      expect(table.texts, <List<String>>[
        <String>['a', 'b'],
        <String>['c', 'd'],
      ]);
      final cell = table.rows.first.cells.first;
      expect(
        <double>[cell.left, cell.right, cell.bottom, cell.top],
        <Matcher>[
          closeTo(10, 0.01),
          closeTo(30, 0.01),
          closeTo(5, 0.01),
          closeTo(50, 0.01),
        ],
      );
    });

    test('has nothing of a pale word over the page', () {
      final table = tablesIn(
        pageOf(
          <String>[
            'BT /F 60 Tf 0.7 0.7 -0.7 0.7 30 -10 Tm (DRAFT) Tj ET',
            'BT /F 90 Tf 5 0 Td (X) Tj ET',
            for (final (a, b, c, d) in box) '$a $b m $c $d l S',
            'BT /F 10 Tf 15 35 Td (a) Tj 90 0 Td (b) Tj ET',
            'BT /F 10 Tf 15 15 Td (c) Tj 90 0 Td (d) Tj ET',
          ].join('\n'),
          resources:
              '/Font <</F <</Type /Font /Subtype /Type1 '
              '/BaseFont /Helvetica>>>>',
        ),
      ).single;
      expect(table.texts, <List<String>>[
        <String>['a', 'b'],
        <String>['c', 'd'],
      ]);
    });

    test('says when letters could not be read', () {
      final table = tablesIn(
        pageOf(
          <String>[
            for (final (a, b, c, d) in box) '$a $b m $c $d l S',
            'BT /F 10 Tf 15 35 Td (a) Tj 90 0 Td (b) Tj 0 -20 Td (c) Tj ET',
            'BT /G 10 Tf 15 15 Td (d) Tj ET',
          ].join('\n'),
          resources:
              '/Font <</F <</Type /Font /Subtype /Type1 '
              '/BaseFont /Helvetica>> /G <</Type /Font /Subtype /Type3 '
              '/Encoding <</Differences [100 /odd]>>>>>>',
        ),
      ).single;
      final cell = table.rows.last.cells.first;
      expect(cell.text, '\uFFFD');
      expect(cell.confidence, PdfCellConfidence.weak);
      expect(cell.doubts, <PdfCellDoubt>{PdfCellDoubt.unreadable});
    });
  });

  group('a table without lines', () {
    test('of LaTeX and Calc is found by its columns', () {
      final latex = tablesIn(pdfSample('pdftex_table')).first;
      expect(latex.texts, <List<String>>[
        <String>['Item', 'Quantity', 'Price'],
        <String>['Monitor', '4', '325,000'],
        <String>['Keyboard', '12', '18,500'],
        <String>['Printer', '2', '410,000'],
      ]);
      final calc = tablesIn(pdfSample('libreoffice_table')).single;
      expect(calc.texts, <List<String>>[
        <String>['السعر', 'الكمية', 'المادة'],
        for (var i = 1; i <= 12; i++) <String>['${i * 1250}', '$i', 'مادة $i'],
      ]);
      expect(
        <PdfFoundTable>[latex, calc].expand(cellsOf).map((cell) {
          expect(cell.doubts, <PdfCellDoubt>{PdfCellDoubt.noLines});
          return cell.confidence;
        }).toSet(),
        <PdfCellConfidence>{PdfCellConfidence.likely},
      );
    });

    test('says when a line may belong to the row above it', () {
      final table = tablesIn(
        drawn(const <(double, double, String)>[
          (10, 80, 'aa'), (80, 80, '1'), (150, 80, '10'), //
          (10, 65, 'bb'), (80, 65, '2'), (150, 65, '20'),
          (10, 50, 'cc'),
          (10, 35, 'dd'), (80, 35, '4'), (150, 35, '40'),
        ]),
      ).single;
      expect(table.texts, hasLength(4));
      expect(
        table.rows[2].cells.first.doubts,
        contains(PdfCellDoubt.mayBelongAbove),
      );
      expect(table.rows[2].cells.first.confidence, PdfCellConfidence.weak);
    });

    test('is not seen in running text or in a list', () {
      final text = <String>[
        for (var i = 0; i < 12; i++)
          'هذا نص عادي طويل لا يحوي أي جدول، ومعه أرقام مثل 125,000 وكلمات.',
      ].join(' ');
      final bytes = PdfBytes();
      PdfDocumentWriter(bytes, style: PdfTextStyle(font: font))
        ..add(PdfText(text))
        ..add(PdfRow(<PdfElement>[PdfText(text), PdfText(text)], spacing: 20))
        ..close();
      expect(tablesIn(bytes.takeBytes()), isEmpty);
      expect(
        tablesIn(
          drawn(<(double, double, String)>[
            for (var i = 0; i < 5; i++) ...<(double, double, String)>[
              (10, 80.0 - i * 12, '${i + 1}.'),
              (30, 80.0 - i * 12, 'word $i'),
            ],
          ]),
        ),
        isEmpty,
      );
    });
  });

  group('tables on two pages', () {
    /// Each page has a title, a table and an end.
    List<PdfFoundTable> of(
      List<({String title, List<List<String>> rows, String end})> pages,
    ) {
      final bytes = PdfBytes();
      final pdf = PdfDocumentWriter(bytes, style: PdfTextStyle(font: font));
      for (final (:title, :rows, :end) in pages) {
        pdf
          ..addPageBreak()
          ..add(PdfText(title))
          ..add(
            PdfTable.text(
              columns: <PdfTableColumn>[
                for (final _ in rows.first) const PdfTableColumn(),
              ],
              rows: rows,
            ),
          )
          ..add(PdfText(end));
      }
      pdf.close();
      return tablesIn(bytes.takeBytes());
    }

    test('are one when only the page number between them changes', () {
      final table = of(<({String title, List<List<String>> rows, String end})>[
        (
          title: 'Sales',
          rows: <List<String>>[
            <String>['Item', 'Price'],
            <String>['a', '1'],
          ],
          end: 'Page 1 of 2',
        ),
        (
          title: 'Sales',
          rows: <List<String>>[
            <String>['Item', 'Price'],
            <String>['b', '2'],
          ],
          end: 'Page 2 of 2',
        ),
      ]).single;
      expect(table.texts, <List<String>>[
        <String>['Item', 'Price'],
        <String>['a', '1'],
        <String>['b', '2'],
      ]);
      expect(table.rows.map((row) => row.page), <int>[0, 0, 1]);
    });

    test('are one when a column is wider on the second', () {
      final bytes = PdfBytes();
      PdfDocumentWriter(bytes, style: PdfTextStyle(font: font))
        ..add(
          PdfTable.text(
            columns: const <PdfTableColumn>[
              PdfTableColumn(width: PdfWidth.fit()),
              PdfTableColumn(),
            ],
            header: const <String>['No', 'Item'],
            rows: <List<String>>[
              for (var i = 1; i <= 120; i++)
                <String>['${i * i * i}', 'item $i'],
            ],
          ),
        )
        ..close();
      final table = tablesIn(bytes.takeBytes()).single;
      expect(table.rows, hasLength(121));
      expect(table.texts.last, <String>['1728000', 'item 120']);
    });

    test('are two invoices when their names change', () {
      final rows = <List<String>>[
        <String>['Item', 'Price'],
        <String>['a', '1'],
      ];
      final tables = of(<({String title, List<List<String>> rows, String end})>[
        (title: 'Invoice 1024', rows: rows, end: 'To: Ali'),
        (title: 'Invoice 1025', rows: rows, end: 'To: Sara'),
      ]);
      expect(tables, hasLength(2));
    });

    test('are two when their columns are not the same', () {
      final tables = of(<({String title, List<List<String>> rows, String end})>[
        (
          title: 'x',
          rows: <List<String>>[
            <String>['a', 'b'],
            <String>['c', 'd'],
          ],
          end: 'y',
        ),
        (
          title: 'x',
          rows: <List<String>>[
            <String>['a', 'b', 'c'],
            <String>['d', 'e', 'f'],
          ],
          end: 'y',
        ),
      ]);
      expect(tables.map((table) => table.columnCount), <int>[2, 3]);
    });
  });

  test('a page asks for its own tables', () {
    final file = switch (openPdf(pdfSample('chrome_table'))) {
      PdfReadSuccess(:final value) => value,
      final failure => fail('$failure'),
    };
    final page = switch (file.readPage(1)) {
      PdfReadSuccess(:final value) => value,
      final failure => fail('$failure'),
    };
    expect(page.tables.single.rows.map((row) => row.page).toSet(), <int>{1});
    final result = file.readTables(pages: <int>[2]);
    expect(result.tables, hasLength(2));
    expect(result.failures, isEmpty);
  });

  test('damage never throws and never hangs', () {
    for (final name in const <String>['reportlab_table', 'pdftex_table']) {
      final whole = pdfSample(name);
      final step = whole.length ~/ 200 + 1;
      for (var at = 0; at < whole.length; at += step) {
        final damaged = Uint8List.fromList(whole)..[at] ^= 0x55;
        if (openPdf(damaged) case PdfReadSuccess(:final value)) {
          value.readTables();
        }
      }
    }
    // Paths with too few numbers, and with numbers too large.
    for (final path in const <String>[
      '1 m 2 l S', 'l l h S', '1 2 3 re f', '9999999999999 0 m 1 1 l S', //
    ]) {
      expect(tablesIn(pageOf(path)), isEmpty);
    }
  });
}
