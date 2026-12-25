import 'package:femtoniq_pdf/src/errors/pdf_text_exception.dart';
import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:femtoniq_pdf/src/shaping/line_shaper.dart';
import 'package:femtoniq_pdf/src/shaping/shaped_line.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';

void main() {
  final shaper = LineShaper(PdfFont.parse(vazirmatnRegular));

  /// The text of each run, from left to right on the page.
  List<String> runsOf(ShapedLine line) => <String>[
    for (final run in line.runs)
      String.fromCharCodes(<int>[
        for (final cluster in run.clusters) ...cluster.codePoints,
      ]),
  ];

  test('puts names and numbers in their place in an Arabic line', () {
    final line = shaper.shape('شركة ABC رقم 0770');
    expect(line.isRightToLeft, isTrue);
    expect(runsOf(line), <String>['0770', ' رقم ', 'ABC', 'شركة ']);
  });

  test('the first letter gives the direction, unless the caller does', () {
    const text = 'ABC شركة';
    expect(shaper.shape(text).isRightToLeft, isFalse);
    expect(runsOf(shaper.shape(text)), <String>['ABC ', 'شركة']);
    final fixed = shaper.shape(text, isRightToLeft: true);
    expect(fixed.isRightToLeft, isTrue);
    expect(runsOf(fixed), <String>[' شركة', 'ABC']);
  });

  test('a phone number stays whole inside an isolate', () {
    // By the Unicode rules, the groups of a number with spaces are read from
    // the right after an Arabic letter.
    expect(runsOf(shaper.shape('هاتف 770 123')), <String>[
      '123',
      ' ',
      '770',
      'هاتف ',
    ]);
    final line = shaper.shape('هاتف \u2066770 123\u2069');
    expect(runsOf(line), <String>['770 123', 'هاتف ']);
    expect(String.fromCharCodes(line.codePoints), 'هاتف 770 123');
  });

  test('refuses text forced against its own direction', () {
    expect(
      () => shaper.shape('ab\u202Ecd\u202C'),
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
        () => shaper.shape(text),
        throwsA(isA<PdfTextException>().having((e) => e.index, 'index', index)),
        reason: text,
      );
    }
  });

  test('an empty line has no runs', () {
    expect(shaper.shape('').runs, isEmpty);
    expect(shaper.shape('').width, 0);
  });
}
