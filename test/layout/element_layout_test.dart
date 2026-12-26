import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';
import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);

  /// The lines of [elements] on a page of [width], with no margins.
  List<PdfTextLine> lay(
    List<PdfElement> elements,
    double width, {
    PdfTextDirection direction = PdfTextDirection.automatic,
  }) => readPdf(
    writePdf(
      elements,
      font: font,
      size: 10,
      format: PdfPageFormat(width, 1000, margins: const PdfInsets()),
      direction: direction,
    ),
  ).pages.single.lines;

  List<String> linesOf(String text, double width) => <String>[
    for (final line in lay(<PdfElement>[PdfText(text)], width)) line.text,
  ];

  group('lines', () {
    test('break at spaces, and hold as many words as they can', () {
      const texts = <String>[
        'السلام عليكم، هذا نص عربي طويل فيه INV-1024 ومبلغ 125,000.50 دينار',
        'بەڕێوەبردنی کۆمپانیا ژمارەی پارەی گوڵ چا و ڤیدیۆ لە سلێمانی',
        'An invoice for ABC Trading, with a number of words that go on',
      ];
      for (final text in texts) {
        for (var width = 90.0; width < 320; width += 23) {
          final lines = lay(<PdfElement>[PdfText(text)], width);
          expect(lines.map((line) => line.text).join(' '), text);
          for (final (i, line) in lines.indexed) {
            expect(line.right - line.left, lessThanOrEqualTo(width + 0.1));
            if (i == 0) continue;
            // The first word of a line has no room on the line before.
            final before = lines[i - 1].text;
            final word = line.text.split(' ').first;
            expect(linesOf('$before $word', width), hasLength(2));
          }
        }
      }
    });

    test('break at line ends, and keep the empty ones', () {
      final lines = lay(<PdfElement>[PdfText('a\nb\r\n\r\nc')], 200);
      final [a, b, c] = lines;
      expect(<String>[a.text, b.text, c.text], <String>['a', 'b', 'c']);
      expect(
        b.baseline - c.baseline,
        closeTo((a.baseline - b.baseline) * 2, 0.01),
      );
    });

    test('a space that joins two words is no place to break', () {
      final width = lay(<PdfElement>[PdfText('aaaa bbbb')], 200).single.right;
      expect(linesOf('aaaa bbbb cc', width + 1), <String>['aaaa bbbb', 'cc']);
      expect(linesOf('x aaaa\u00A0bbbb', width + 1), <String>[
        'x',
        'aaaa\u00A0bbbb',
      ]);
    });

    test('a long word breaks between letters, never before a mark', () {
      const word = 'مُحَمَّدٌمُحَمَّدٌمُحَمَّدٌ';
      final lines = linesOf(word, 24);
      expect(lines.length, greaterThan(2));
      expect(lines.join(), word);
      expect(
        lines.any((line) => line.startsWith(RegExp('[\u064B-\u0652]'))),
        isFalse,
      );
    });

    test('a number is drawn smaller, never cut or broken', () {
      double sizeAt(double width) {
        final line = lay(<PdfElement>[PdfText('1,250,000.75')], width).single;
        expect(line.text, '1,250,000.75');
        expect(line.right, lessThanOrEqualTo(width + 0.05));
        return line.right - line.left;
      }

      final full = sizeAt(500);
      expect(sizeAt(full * 0.9), closeTo(full * 0.9, 0.1));
      expect(sizeAt(full * 0.71), closeTo(full * 0.71, 0.1));
      expect(
        () => sizeAt(full * 0.69),
        throwsA(
          isA<PdfTextException>().having(
            (e) => e.error,
            'error',
            PdfTextError.numberTooWide,
          ),
        ),
      );
      // The letters around a number may leave it.
      expect(linesOf('المبلغ:1,250,000.75', full + 1), <String>[
        'المبلغ:',
        '1,250,000.75',
      ]);
      expect(linesOf('ABC-12.5%x', 40), <String>['ABC', '-12.5%x']);
    });

    test('a fault is counted over the whole text', () {
      expect(
        () => linesOf('ab\r\nc 漢', 200),
        throwsA(isA<PdfTextException>().having((e) => e.index, 'index', 6)),
      );
    });

    test('a bigger span makes room for itself', () {
      final [a, b, c] = lay(<PdfElement>[
        PdfText('a'),
        PdfText.spans(<PdfTextSpan>[
          const PdfTextSpan('b'),
          PdfTextSpan('B', style: PdfTextStyle(font: font, size: 30)),
        ]),
        PdfText('c'),
      ], 200);
      final up = font.ascent / font.unitsPerEm;
      final down = -font.descent / font.unitsPerEm;
      expect(a.baseline - b.baseline, closeTo(10 * down + 30 * up, 0.01));
      expect(b.baseline - c.baseline, closeTo(30 * down + 10 * up, 0.01));
    });

    test('are as far apart as the style says', () {
      double gap(double lineHeight) {
        final style = PdfTextStyle(
          font: font,
          size: 10,
          lineHeight: lineHeight,
        );
        final [a, b] = lay(<PdfElement>[PdfText('a\nb', style: style)], 200);
        return a.baseline - b.baseline;
      }

      expect(gap(1.5), closeTo(gap(1) * 1.5, 0.01));
    });
  });

  group('a row', () {
    test('shares the room that fixed widths leave', () {
      final row = PdfRow(
        <PdfElement>[PdfText('a'), PdfText('b'), PdfText('c')],
        widths: const <PdfWidth>[
          PdfWidth.share(2),
          PdfWidth.points(50),
          PdfWidth.share(1),
        ],
        spacing: 10,
      );
      // 270 less 50 and two spaces leaves 200.
      final lefts = <double>[
        for (final line in lay(<PdfElement>[row], 270)) line.left,
      ];
      expect(lefts[0], closeTo(0, 0.05));
      expect(lefts[1], closeTo(400 / 3 + 10, 0.05));
      expect(lefts[2], closeTo(400 / 3 + 70, 0.05));
    });

    test('starts at the right in a right-to-left document', () {
      final row = PdfRow(<PdfElement>[PdfText('الاسم'), PdfText('125.50')]);
      final [name, amount] = lay(
        <PdfElement>[row],
        200,
        direction: PdfTextDirection.rightToLeft,
      );
      expect(name.text, 'الاسم');
      expect(name.right, closeTo(200, 0.05));
      expect(amount.right, closeTo(100, 0.05));
    });

    test('holds columns, padding and rows', () {
      final [a, b, c, d] = lay(<PdfElement>[
        PdfRow(<PdfElement>[
          PdfPadding(
            const PdfInsets.symmetric(horizontal: 15, vertical: 5),
            PdfColumn(<PdfElement>[PdfText('a'), PdfText('b')], spacing: 7),
          ),
          PdfRow(<PdfElement>[PdfText('c'), PdfText('d')]),
        ]),
      ], 200)..sort((a, b) => a.text.compareTo(b.text));
      final height = 10 * (font.ascent - font.descent) / font.unitsPerEm;
      expect(
        <double>[a.left, b.left, c.left, d.left],
        <Matcher>[
          for (final x in <int>[15, 15, 100, 150]) closeTo(x, 0.05),
        ],
      );
      expect(a.baseline - b.baseline, closeTo(height + 7, 0.01));
      expect(c.baseline - a.baseline, closeTo(5, 0.01));
    });

    test('refuses widths that cannot be', () {
      for (final widths in const <List<PdfWidth>>[
        <PdfWidth>[PdfWidth.share(1)],
        <PdfWidth>[PdfWidth.points(150), PdfWidth.points(100)],
        <PdfWidth>[PdfWidth.points(200), PdfWidth.share(1)],
        <PdfWidth>[PdfWidth.points(-1), PdfWidth.share(1)],
        <PdfWidth>[PdfWidth.share(0), PdfWidth.share(0)],
        <PdfWidth>[PdfWidth.share(double.infinity), PdfWidth.share(1)],
      ]) {
        final row = PdfRow(<PdfElement>[
          PdfText('a'),
          PdfText('b'),
        ], widths: widths);
        expect(() => lay(<PdfElement>[row], 200), throwsArgumentError);
      }
    });
  });
}
