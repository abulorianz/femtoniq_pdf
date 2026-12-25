import 'package:femtoniq_pdf/src/errors/pdf_text_exception.dart';
import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:femtoniq_pdf/src/shaping/arabic_shaper.dart';
import 'package:femtoniq_pdf/src/shaping/shaped_line.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import 'harfbuzz_expected.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);
  final shaper = ArabicShaper(font);

  List<int> numbersOf(ShapedLine line) => <int>[
    for (final cluster in line.clusters)
      for (final glyph in cluster.glyphs) ...<int>[
        glyph.glyph,
        glyph.x,
        glyph.y,
      ],
  ];

  group('draws the same as HarfBuzz', () {
    for (final (text, width, numbers) in harfbuzzLines) {
      test(text, () {
        final line = shaper.shape(text);
        expect(numbersOf(line), numbers);
        expect(line.width, width);
      });
    }
  });

  group('the Kurdish letters', () {
    // The letters that join only the one before them have two shapes, the
    // others four: 32 in all.
    const twoShapes = 'ڕۆەژ';
    const fourShapes = 'ڵێڤگچپ';

    Set<int> shapesOf(String letter) {
      final code = letter.runes.single;
      return <int>{
        for (final text in <String>[
          letter,
          '$letterب',
          'ب$letterب',
          'ب$letter',
        ])
          for (final cluster in shaper.shape(text).clusters)
            if (cluster.codePoints.single == code) cluster.glyphs.single.glyph,
      };
    }

    for (final code in twoShapes.runes) {
      final letter = String.fromCharCode(code);
      test('$letter has 2 shapes', () => expect(shapesOf(letter).length, 2));
    }
    for (final code in fourShapes.runes) {
      final letter = String.fromCharCode(code);
      test('$letter has 4 shapes', () => expect(shapesOf(letter).length, 4));
    }
  });

  test('every line keeps its text, in the order it was typed', () {
    for (final (text, _, _) in harfbuzzLines) {
      final codePoints = <int>[
        for (final cluster in shaper.shape(text).clusters)
          ...cluster.codePoints,
      ];
      expect(String.fromCharCodes(codePoints), text);
    }
  });

  test('refuses a letter the font has no shape for', () {
    // U+063B, a letter of old African writing.
    expect(
      () => shaper.shape('ب\u063B'),
      throwsA(
        isA<PdfTextException>()
            .having((e) => e.error, 'error', PdfTextError.missingGlyph)
            .having((e) => e.codePoint, 'codePoint', 0x063B)
            .having((e) => e.index, 'index', 1),
      ),
    );
  });

  test('refuses what needs the bidirectional algorithm', () {
    for (final text in <String>['رقم 5', 'شركة ABC', '(نص)', 'א']) {
      expect(
        () => shaper.shape(text),
        throwsA(
          isA<PdfTextException>().having(
            (e) => e.error,
            'error',
            PdfTextError.unsupportedCharacter,
          ),
        ),
        reason: text,
      );
    }
  });
}
