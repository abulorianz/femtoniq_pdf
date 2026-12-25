import 'package:femtoniq_pdf/src/errors/pdf_text_exception.dart';
import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:femtoniq_pdf/src/shaping/line_shaper.dart';
import 'package:femtoniq_pdf/src/shaping/shaped_line.dart';
import 'package:test/test.dart';

import '../fonts/amiri_regular.dart';
import '../fonts/vazirmatn_regular.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);
  final amiri = PdfFont.parse(amiriRegular);
  final shaper = LineShaper();

  ShapedLine shape(String text, {bool? isRightToLeft}) => shaper.shape(
    <FontSpan>[(text: text, font: font)],
    isRightToLeft: isRightToLeft,
  );

  /// The text of each run, from left to right on the page.
  List<String> runsOf(ShapedLine line) => <String>[
    for (final run in line.runs)
      String.fromCharCodes(<int>[
        for (final cluster in run.clusters) ...cluster.codePoints,
      ]),
  ];

  test('puts names and numbers in their place in an Arabic line', () {
    final line = shape('شركة ABC رقم 0770');
    expect(line.isRightToLeft, isTrue);
    expect(runsOf(line), <String>['0770', ' رقم ', 'ABC', 'شركة ']);
  });

  test('the first letter gives the direction, unless the caller does', () {
    const text = 'ABC شركة';
    expect(shape(text).isRightToLeft, isFalse);
    expect(runsOf(shape(text)), <String>['ABC ', 'شركة']);
    final fixed = shape(text, isRightToLeft: true);
    expect(fixed.isRightToLeft, isTrue);
    expect(runsOf(fixed), <String>[' شركة', 'ABC']);
  });

  test('a phone number stays whole inside an isolate', () {
    // By the Unicode rules, the groups of a number with spaces are read from
    // the right after an Arabic letter.
    expect(runsOf(shape('هاتف 770 123')), <String>['123', ' ', '770', 'هاتف ']);
    final line = shape('هاتف \u2066770 123\u2069');
    expect(runsOf(line), <String>['770 123', 'هاتف ']);
    expect(String.fromCharCodes(line.codePoints), 'هاتف 770 123');
  });

  test('refuses text forced against its own direction', () {
    expect(
      () => shape('ab\u202Ecd\u202C'),
      throwsA(
        isA<PdfTextException>()
            .having((e) => e.error, 'error', PdfTextError.unsupportedCharacter)
            .having((e) => e.index, 'index', 2),
      ),
    );
  });

  test('counts the place of a fault over the whole line', () {
    for (final (text, index) in <(String, int)>[
      ('شركة ABC א', 9),
      ('\u200Fا\u200F \u0301', 4),
      ('ABC 漢', 4),
    ]) {
      expect(
        () => shape(text),
        throwsA(isA<PdfTextException>().having((e) => e.index, 'index', index)),
        reason: text,
      );
    }
  });

  test('an empty line has no runs', () {
    expect(shape('').runs, isEmpty);
    expect(shape('').widthAt(10), 0);
  });

  group('several fonts on a line', () {
    test('each part is drawn in its own', () {
      final line = shaper.shape(<FontSpan>[
        (text: 'المجموع: ', font: font),
        (text: '1,250 ', font: amiri),
        (text: 'Total', font: font),
      ]);
      expect(runsOf(line), <String>['Total', ' ', '1,250', 'المجموع: ']);
      expect(
        <PdfFont>[for (final run in line.runs) run.font],
        <PdfFont>[font, amiri, amiri, font],
      );
      expect(String.fromCharCodes(line.codePoints), 'المجموع: 1,250 Total');
      expect(line.isRightToLeft, isTrue);
      // The two count in different units.
      expect(<int>[font.unitsPerEm, amiri.unitsPerEm], <int>[2048, 1000]);
      final [total, space, amount, label] = line.runs;
      expect(
        line.widthAt(10),
        closeTo(
          (total.width + label.width) / 204.8 +
              (space.width + amount.width) / 100,
          1e-9,
        ),
      );
    });

    test('letters join over the border of two', () {
      List<int> glyphsOf(ShapedRun run) => <int>[
        for (final cluster in run.clusters)
          for (final glyph in cluster.glyphs) glyph.glyph,
      ];
      final whole = glyphsOf(shape('محمد').runs.single);
      final split = shaper.shape(<FontSpan>[
        (text: 'مح', font: font),
        (text: 'مد', font: amiri),
      ]);
      expect(runsOf(split), <String>['مد', 'مح']);
      expect(glyphsOf(split.runs.last), whole.sublist(0, 2));
    });

    test('a mark is drawn in the font of its letter', () {
      final line = shaper.shape(<FontSpan>[
        (text: 'ب', font: font),
        (text: '\u064Eم', font: amiri),
      ]);
      expect(runsOf(line), <String>['م', 'ب\u064E']);
    });

    test('counts the place of a fault over all of them', () {
      expect(
        () => shaper.shape(<FontSpan>[
          (text: 'abc', font: font),
          (text: 'd漢', font: amiri),
        ]),
        throwsA(isA<PdfTextException>().having((e) => e.index, 'index', 4)),
      );
    });
  });
}
