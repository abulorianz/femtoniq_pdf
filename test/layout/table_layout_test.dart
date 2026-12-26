import 'dart:math';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';
import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_bold.dart';
import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);
  final lineHeight = 10 * (font.ascent - font.descent) / font.unitsPerEm;

  List<PdfPageText> pagesOf(
    List<PdfElement> elements, {
    double width = 300,
    double height = 1000,
    PdfTextDirection direction = PdfTextDirection.automatic,
  }) => readPdf(
    writePdf(
      elements,
      font: font,
      size: 10,
      format: PdfPageFormat(width, height, margins: const PdfInsets()),
      direction: direction,
    ),
  ).pages;

  List<List<String>> textsIn(List<PdfPageText> pages) => <List<String>>[
    for (final page in pages)
      <String>[for (final line in page.lines) line.text],
  ];

  const two = <PdfTableColumn>[PdfTableColumn(), PdfTableColumn()];

  group('rows of their own look', () {
    PdfTable tableOf(List<PdfTableRow> foot, {int rows = 1}) => PdfTable.styled(
      columns: const <PdfTableColumn>[
        PdfTableColumn(width: PdfWidth.fit()),
        PdfTableColumn(width: PdfWidth.fit()),
        PdfTableColumn(width: PdfWidth.fit()),
      ],
      rows: <PdfTableRow>[
        for (var i = 0; i < rows; i++)
          PdfTableRow(<PdfElement>[
            PdfText('a${100 + i}'),
            PdfText('b${100 + i}'),
            PdfText('c${100 + i}'),
          ]),
      ],
      foot: foot,
      // Enough for the reader to tell the cells apart.
      cellPadding: const PdfInsets.symmetric(horizontal: 15),
    );

    PdfTableRow total(List<int> spans, [String amount = '1']) => PdfTableRow(
      <PdfElement>[PdfText('sum'), PdfText(amount)],
      spans: spans,
    );

    test('a cell over two columns leaves the next one in its place', () {
      final lines = pagesOf(<PdfElement>[
        tableOf(<PdfTableRow>[
          total(const <int>[2, 1]),
        ]),
      ]).single.lines;
      double xOf(String text) =>
          lines.firstWhere((line) => line.text == text).left;
      expect(xOf('sum'), closeTo(xOf('a100'), 0.01));
      expect(xOf('1'), closeTo(xOf('c100'), 0.01));
    });

    test('the columns are as wide as the foot needs from the first page', () {
      final foot = <PdfTableRow>[
        total(const <int>[2, 1], '1,234,567,890,123'),
      ];
      final pages = pagesOf(<PdfElement>[
        tableOf(foot, rows: 150),
      ], height: 300);
      final starts = <String>{
        for (final page in pages)
          for (final line in page.lines)
            if (line.text.startsWith('c') || line.text.startsWith('1,'))
              line.left.toStringAsFixed(1),
      };
      expect(starts, hasLength(1));
      expect(pages.last.lines.last.text, '1,234,567,890,123');
    });

    test('spans that do not add up are an error', () {
      for (final spans in const <List<int>>[
        <int>[1, 1],
        <int>[3, 0],
        <int>[3],
        <int>[2, 2],
      ]) {
        expect(
          () => pagesOf(<PdfElement>[
            tableOf(<PdfTableRow>[total(spans)]),
          ]),
          throwsArgumentError,
          reason: '$spans',
        );
      }
    });
  });

  group('room above a row', () {
    PdfTable tableOf(int before) => PdfTable.styled(
      columns: const <PdfTableColumn>[PdfTableColumn()],
      header: <PdfElement>[PdfText('head')],
      rows: <PdfTableRow>[
        for (var i = 0; i < before; i++)
          PdfTableRow(<PdfElement>[PdfText('r$i')]),
        PdfTableRow(<PdfElement>[PdfText('apart')], spaceAbove: 12),
      ],
    );

    test('is there in the middle of a page, and not below a header', () {
      // Each row is a line and the padding of its cell high.
      final rowHeight = lineHeight + 6;
      final tops = <bool>{};
      for (var before = 0; before < 20; before++) {
        final lines = pagesOf(<PdfElement>[
          tableOf(before),
        ], height: 200).last.lines;
        final at = lines.indexWhere((line) => line.text == 'apart');
        final isTop = lines[at - 1].text == 'head';
        tops.add(isTop);
        expect(
          lines[at - 1].baseline - lines[at].baseline,
          closeTo(isTop ? rowHeight : rowHeight + 12, 0.02),
          reason: '$before rows before',
        );
      }
      expect(tops, <bool>{true, false});
    });

    test('must not be negative', () {
      expect(
        () => pagesOf(<PdfElement>[
          PdfTable.styled(
            columns: const <PdfTableColumn>[PdfTableColumn()],
            rows: <PdfTableRow>[
              PdfTableRow(<PdfElement>[PdfText('a')], spaceAbove: -1),
            ],
          ),
        ]),
        throwsArgumentError,
      );
    });
  });

  test('a whole text widens its column, and never breaks at a space', () {
    final pages = pagesOf(<PdfElement>[
      PdfTable(
        columns: const <PdfTableColumn>[
          PdfTableColumn(),
          PdfTableColumn(width: PdfWidth.fit()),
        ],
        rows: <List<PdfElement>>[
          for (var i = 0; i < 120; i++)
            <PdfElement>[
              PdfText('n$i'),
              PdfText(i < 110 ? '1 IQD' : '1,000,000 IQD', isWhole: true),
            ],
        ],
      ),
    ]);
    final texts = textsIn(pages).expand((page) => page);
    expect(texts.where((text) => text == '1,000,000 IQD'), hasLength(10));
  });

  test('a whole text that cannot fit is an error', () {
    expect(
      () => pagesOf(<PdfElement>[
        PdfText('one two three four', isWhole: true),
      ], width: 40),
      throwsA(
        isA<PdfTextException>().having(
          (e) => e.error,
          'error',
          PdfTextError.numberTooWide,
        ),
      ),
    );
  });

  group('on many pages', () {
    test('no row is lost or repeated, and each page has the header', () {
      final random = Random(3);
      for (var round = 0; round < 60; round++) {
        final count = random.nextInt(60);
        final rows = <List<String>>[
          for (var i = 0; i < count; i++)
            <String>[
              <String>[
                for (var j = 0; j <= random.nextInt(4); j++) 'r$i.$j',
              ].join('\n'),
              'x$i',
            ],
        ];
        final table = PdfTable.text(
          columns: two,
          header: const <String>['name', 'number'],
          rows: rows,
        );
        // On its own, and inside another element.
        for (final element in <PdfElement>[
          table,
          PdfColumn(<PdfElement>[table]),
        ]) {
          final pages = textsIn(
            pagesOf(<PdfElement>[
              PdfSpace(random.nextInt(150).toDouble()),
              element,
              PdfText('end'),
            ], height: 100 + random.nextInt(200).toDouble()),
          );
          expect(pages.last.last, 'end');
          final all = pages.expand((page) => page).toList()..removeLast();
          for (final page in pages) {
            final hasRows = page.any((text) => text.startsWith(RegExp('[rx]')));
            if (hasRows) expect(page.take(2), <String>['name', 'number']);
          }
          expect(all.where((text) => text.startsWith('r')).toList(), <String>[
            for (final row in rows) ...row.first.split('\n'),
          ]);
          expect(all.where((text) => text.startsWith('x')).toList(), <String>[
            for (final row in rows) row.last,
          ]);
          // A row stays on one page.
          for (final page in pages) {
            for (final text in page.where((text) => text.startsWith('x'))) {
              final row = rows[int.parse(text.substring(1))];
              expect(page, containsAll(row.first.split('\n')));
            }
          }
        }
      }
    });

    test('the header never stands alone at the end of a page', () {
      final table = PdfTable.text(
        columns: two,
        header: const <String>['h', 'i'],
        rows: const <List<String>>[
          <String>['a', 'b'],
        ],
        cellPadding: const PdfInsets(),
      );
      final pages = textsIn(
        pagesOf(<PdfElement>[
          PdfText('1\n2\n3'),
          table,
        ], height: lineHeight * 4.5),
      );
      expect(pages, <List<String>>[
        <String>['1', '2', '3'],
        <String>['h', 'i', 'a', 'b'],
      ]);
    });

    test('only a row higher than a page is divided', () {
      final long = <String>[for (var i = 0; i < 20; i++) 'l$i'];
      final pages = textsIn(
        pagesOf(<PdfElement>[
          PdfTable.text(
            columns: two,
            header: const <String>['h', 'i'],
            rows: <List<String>>[
              const <String>['a', 'b'],
              <String>[long.join('\n'), 'c'],
              const <String>['d', 'e'],
            ],
            cellPadding: const PdfInsets(),
          ),
        ], height: lineHeight * 9.5),
      );
      expect(pages, <List<String>>[
        <String>['h', 'i', 'a', 'b', 'l0', 'c', ...long.getRange(1, 7)],
        <String>['h', 'i', ...long.getRange(7, 15)],
        <String>['h', 'i', ...long.skip(15), 'd', 'e'],
      ]);
    });

    test('a row that fits on a page, but not below the header, is divided', () {
      final pages = textsIn(
        pagesOf(<PdfElement>[
          PdfTable.text(
            columns: const <PdfTableColumn>[PdfTableColumn()],
            header: const <String>['h'],
            rows: const <List<String>>[
              <String>['1\n2\n3\n4\n5'],
            ],
            cellPadding: const PdfInsets(),
          ),
        ], height: lineHeight * 5.5),
      );
      expect(pages, <List<String>>[
        <String>['h', '1', '2', '3', '4'],
        <String>['h', '5'],
      ]);
    });

    test('rows are asked for as they are written', () {
      var asked = 0;
      Iterable<List<String>> rows() sync* {
        for (; asked < 5000; asked++) {
          yield <String>['row $asked', '$asked'];
        }
      }

      final sink = _Sizes(() => asked);
      PdfDocumentWriter(sink, style: PdfTextStyle(font: font))
        ..add(
          PdfTable.text(
            columns: const <PdfTableColumn>[
              PdfTableColumn(width: PdfWidth.fit()),
              PdfTableColumn(),
            ],
            rows: rows(),
          ),
        )
        ..close();
      expect(asked, 5000);
      // The first page is out long before the last row is made.
      expect(sink.firstPageAfter, lessThan(200));
    });
  });

  group('columns', () {
    /// The left end of each text of a row.
    Map<String, PdfTextLine> placesOf(PdfElement table, {double width = 300}) =>
        <String, PdfTextLine>{
          for (final line in pagesOf(<PdfElement>[
            table,
          ], width: width).single.lines)
            line.text: line,
        };

    double widthOf(String text) {
      final line = placesOf(PdfText(text))[text]!;
      return line.right - line.left;
    }

    test('fit the header and the first 100 rows', () {
      final places = placesOf(
        PdfTable.text(
          columns: const <PdfTableColumn>[
            PdfTableColumn(width: PdfWidth.fit()),
            PdfTableColumn(width: PdfWidth.fit()),
            PdfTableColumn(),
          ],
          header: const <String>['id', 'Amount paid', 'note'],
          rows: const <List<String>>[
            <String>['1', '5', 'a'],
            <String>['1,250,000', '6', 'b'],
          ],
          cellPadding: const PdfInsets.symmetric(horizontal: 5),
        ),
      );
      final second = widthOf('1,250,000') + 10;
      expect(places['Amount paid']!.left, closeTo(second + 5, 0.1));
      expect(
        places['a']!.left,
        closeTo(second + widthOf('Amount paid') + 15, 0.1),
      );
    });

    test('the widest gives way when there is no room', () {
      final long = 'a long text ' * 20;
      final table = PdfTable.text(
        columns: const <PdfTableColumn>[
          PdfTableColumn(width: PdfWidth.fit()),
          PdfTableColumn(width: PdfWidth.fit()),
        ],
        rows: <List<String>>[
          <String>[long.trim(), '1,250,000'],
        ],
        cellPadding: const PdfInsets.symmetric(horizontal: 8),
      );
      final amount = placesOf(table)['1,250,000']!;
      expect(amount.right, closeTo(292, 0.1));
      expect(amount.right - amount.left, closeTo(widthOf('1,250,000'), 0.1));
    });

    test('a quarter stays for the shares', () {
      final places = placesOf(
        PdfTable.text(
          columns: const <PdfTableColumn>[
            PdfTableColumn(width: PdfWidth.fit()),
            PdfTableColumn(),
          ],
          rows: <List<String>>[
            <String>[('a long text ' * 20).trim(), 'x'],
          ],
          cellPadding: const PdfInsets.symmetric(horizontal: 8),
        ),
      );
      expect(places['x']!.left, closeTo(225 + 8, 0.1));
    });

    test('a longer text after the first 100 rows breaks', () {
      final lines = pagesOf(<PdfElement>[
        PdfTable.text(
          columns: const <PdfTableColumn>[
            PdfTableColumn(width: PdfWidth.fit()),
            PdfTableColumn(),
          ],
          rows: <List<String>>[
            for (var i = 0; i < 100; i++) const <String>['word', '-'],
            const <String>['word word', '-'],
          ],
          cellPadding: const PdfInsets.symmetric(horizontal: 8),
        ),
      ], height: 5000).single.lines;
      expect(lines.where((line) => line.text == 'word'), hasLength(102));
    });

    test('give their texts a style and a side', () {
      final bold = PdfTextStyle(font: PdfFont.parse(vazirmatnBold), size: 20);
      PdfElement tableOf(List<PdfElement> row) => PdfTable(
        columns: <PdfTableColumn>[
          PdfTableColumn(align: PdfTextAlign.end, style: bold),
        ],
        header: <PdfElement>[PdfText('head')],
        rows: <List<PdfElement>>[row],
      );
      final places = placesOf(tableOf(<PdfElement>[PdfText('cell')]));
      expect(places['head']!.right, closeTo(296, 0.05));
      expect(places['cell']!.right, closeTo(296, 0.05));
      final width = places['cell']!.right - places['cell']!.left;
      expect(width, greaterThan(widthOf('cell') * 1.9));
      // What the text says itself comes first.
      final own = placesOf(
        tableOf(<PdfElement>[
          PdfText(
            'cell',
            align: PdfTextAlign.start,
            style: PdfTextStyle(font: font, size: 10),
          ),
        ]),
      )['cell']!;
      expect(own.left, closeTo(4, 0.05));
      expect(own.right - own.left, closeTo(widthOf('cell'), 0.05));
    });

    test('start at the right in a right-to-left document', () {
      final lines = pagesOf(<PdfElement>[
        PdfTable.text(
          columns: two,
          header: const <String>['الاسم', 'المبلغ'],
          rows: const <List<String>>[
            <String>['گوڵ', '125.50'],
          ],
        ),
      ], direction: PdfTextDirection.rightToLeft).single.lines;
      expect(
        <String>[for (final line in lines) line.text],
        <String>['الاسم', 'المبلغ', 'گوڵ', '125.50'],
      );
      expect(lines[2].right, closeTo(296, 0.05));
      expect(lines[3].right, closeTo(146, 0.05));
    });

    test('a table fits into a row', () {
      final lines = pagesOf(<PdfElement>[
        PdfRow(
          <PdfElement>[
            PdfTable.text(
              columns: const <PdfTableColumn>[
                PdfTableColumn(width: PdfWidth.points(30)),
                PdfTableColumn(width: PdfWidth.fit()),
              ],
              rows: const <List<String>>[
                <String>['a', 'bbbb'],
              ],
              cellPadding: const PdfInsets(),
            ),
            PdfText('c'),
          ],
          widths: const <PdfWidth>[PdfWidth.fit(), PdfWidth.share(1)],
          spacing: 20,
        ),
      ]).single.lines;
      expect(lines.last.left, closeTo(50 + widthOf('bbbb'), 0.1));
    });
  });

  group('a longer number after the first 100 rows', () {
    const padding = PdfInsets.symmetric(horizontal: 8);
    final grown = <int>[
      for (var i = 1; i <= 110; i++) i,
      for (final start in const <int>[1000, 10000, 100000])
        for (var i = start - 5; i < start + 5; i++) i,
    ];

    PdfTable tableOf(
      Iterable<int> numbers, {
      PdfWidth width = const PdfWidth.fit(),
    }) => PdfTable.text(
      columns: <PdfTableColumn>[
        PdfTableColumn(width: width),
        const PdfTableColumn(),
      ],
      header: const <String>['n', 'name'],
      rows: numbers.map((number) => <String>['$number', 'x$number']),
      cellPadding: padding,
    );

    double fullWidthOf(String text) {
      final line = pagesOf(<PdfElement>[PdfText(text)]).single.lines.single;
      return line.right - line.left;
    }

    /// Checks that each number is there once, in full size.
    void expectAll(List<PdfPageText> pages, List<int> numbers) {
      final lines = <PdfTextLine>[
        for (final page in pages)
          for (final line in page.lines)
            if (int.tryParse(line.text) != null) line,
      ];
      expect(
        <String>[for (final line in lines) line.text],
        <String>[for (final number in numbers) '$number'],
      );
      for (final line in lines) {
        expect(
          line.right - line.left,
          closeTo(fullWidthOf(line.text), 0.05),
          reason: line.text,
        );
      }
    }

    test('widens the column from a new page on', () {
      final pages = pagesOf(<PdfElement>[tableOf(grown)], height: 5000);
      expectAll(pages, grown);
      for (final page in pages) {
        expect(page.lines.first.text, 'n');
        // One place for the names of a page, its header among them.
        final names = page.lines.where(
          (line) => line.text.startsWith(RegExp('x|name')),
        );
        for (final name in names) {
          expect(name.left, closeTo(names.first.left, 0.05));
        }
      }
      // Not for each digit more: 1,000 leaves room for a while.
      expect(pages, hasLength(3));
      expect(pages[1].lines[2].text, '1000');
    });

    test('has room from the start when the longest is named', () {
      final pages = pagesOf(<PdfElement>[
        tableOf(grown, width: const PdfWidth.fit(longest: '100,000')),
      ], height: 5000);
      expectAll(pages, grown);
      expect(
        pages.single.lines[1].left,
        closeTo(fullWidthOf('100,000') + 24, 0.1),
      );
    });

    test('widens a table inside another element all the way', () {
      final pages = pagesOf(<PdfElement>[
        PdfColumn(<PdfElement>[tableOf(grown)]),
      ], height: 5000);
      expectAll(pages, grown);
      final names = pages.single.lines.where(
        (line) => line.text.startsWith(RegExp('x|name')),
      );
      for (final name in names) {
        expect(name.left, closeTo(names.first.left, 0.05));
      }
    });

    test('is drawn smaller only where there is no room at all', () {
      final wide = '9' * 30;
      final full = fullWidthOf(wide);
      final table = PdfTable.text(
        columns: const <PdfTableColumn>[
          PdfTableColumn(width: PdfWidth.fit()),
          PdfTableColumn(width: PdfWidth.points(100)),
        ],
        rows: <List<String>>[
          for (var i = 0; i < 100; i++) const <String>['1', 'a'],
          <String>[wide, 'b'],
          const <String>['1000', 'c'],
        ],
        cellPadding: padding,
      );
      final pages = pagesOf(
        <PdfElement>[table],
        width: 100 + 16 + full * 0.8,
        height: 5000,
      );
      final lines = pages.expand((page) => page.lines).toList();
      final number = lines.singleWhere((line) => line.text == wide);
      expect(number.right - number.left, closeTo(full * 0.8, 0.2));
      // The next one still gets the room it needs.
      final next = lines.singleWhere((line) => line.text == '1000');
      expect(next.right - next.left, closeTo(fullWidthOf('1000'), 0.05));
    });
  });

  test('a part of a row is as wide as the longest text it names', () {
    final row = PdfRow(
      <PdfElement>[PdfText('1'), PdfText('b')],
      widths: const <PdfWidth>[
        PdfWidth.fit(longest: '1,250,000'),
        PdfWidth.share(1),
      ],
      spacing: 20,
    );
    final longest = pagesOf(<PdfElement>[
      PdfText('1,250,000'),
    ]).single.lines.single;
    expect(
      pagesOf(<PdfElement>[row]).single.lines.last.left,
      closeTo(longest.right + 20, 0.1),
    );
  });

  test('an empty table shows its header', () {
    PdfElement tableOf(List<String>? header) => PdfTable.text(
      columns: two,
      header: header,
      rows: const <List<String>>[],
    );
    expect(
      textsIn(
        pagesOf(<PdfElement>[
          tableOf(const <String>['h', 'i']),
          tableOf(null),
          PdfColumn(<PdfElement>[tableOf(null)]),
        ]),
      ).single,
      <String>['h', 'i'],
    );
  });

  test('refuses rows that do not match the columns', () {
    for (final table in <PdfTable>[
      PdfTable.text(
        columns: const <PdfTableColumn>[],
        rows: const <List<String>>[],
      ),
      PdfTable.text(
        columns: two,
        header: const <String>['h'],
        rows: const <List<String>>[],
      ),
      PdfTable.text(
        columns: two,
        rows: const <List<String>>[
          <String>['a', 'b'],
          <String>['c'],
        ],
      ),
    ]) {
      expect(() => pagesOf(<PdfElement>[table]), throwsArgumentError);
      expect(
        () => pagesOf(<PdfElement>[
          PdfColumn(<PdfElement>[table]),
        ]),
        throwsArgumentError,
      );
    }
  });

  test('a header as high as the page is an error, not an endless file', () {
    final table = PdfTable.text(
      columns: const <PdfTableColumn>[PdfTableColumn()],
      header: const <String>['1\n2\n3\n4\n5'],
      rows: const <List<String>>[
        <String>['a'],
      ],
    );
    expect(
      () => pagesOf(<PdfElement>[table], height: lineHeight * 4),
      throwsA(
        isA<PdfTextException>().having(
          (e) => e.error,
          'error',
          PdfTextError.lineTooHigh,
        ),
      ),
    );
  });
}

/// Notes how many rows were made when the first page went out.
final class _Sizes implements Sink<List<int>> {
  _Sizes(this._asked);

  final int Function() _asked;
  int? firstPageAfter;

  @override
  void add(List<int> data) {
    if (_asked() > 0) firstPageAfter ??= _asked();
  }

  @override
  void close() {}
}
