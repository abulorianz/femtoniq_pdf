import 'package:femtoniq_pdf/src/errors/pdf_text_exception.dart';
import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:femtoniq_pdf/src/shaping/arabic_rules.dart';
import 'package:femtoniq_pdf/src/shaping/latin_rules.dart';
import 'package:femtoniq_pdf/src/shaping/run_shaper.dart';
import 'package:femtoniq_pdf/src/shaping/script_rules.dart';
import 'package:femtoniq_pdf/src/shaping/shaped_line.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../test_fonts.dart';
import 'harfbuzz_expected.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);
  final shaper = RunShaper(font);

  void matchesHarfbuzz(
    PdfFont font,
    List<HarfbuzzLine> lines,
    ScriptRules rules,
  ) {
    for (final (text, languageTag, width, numbers) in lines) {
      test(text, () {
        final run = RunShaper(
          font,
          languageTag: languageTag,
        ).shape(text.runes.toList(), rules, size: 10);
        expect(<int>[
          for (final cluster in run.clusters)
            for (final glyph in cluster.glyphs) ...<int>[
              glyph.glyph,
              glyph.x,
              glyph.y,
            ],
        ], numbers);
        expect(run.width, width);
        expect(String.fromCharCodes(_codePointsOf(run)), text);
      });
    }
  }

  for (final (bytes, arabic, latin) in testFonts) {
    final font = PdfFont.parse(bytes);
    group('${font.postScriptName} is drawn the same as by HarfBuzz', () {
      matchesHarfbuzz(font, arabic, const ArabicRules());
      matchesHarfbuzz(font, latin, const LatinRules());
    });
  }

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
          for (final cluster
              in shaper
                  .shape(text.runes.toList(), const ArabicRules(), size: 10)
                  .clusters)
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

  test('Turkish keeps the dot of its i next to f', () {
    int glyphs(String? languageTag) => RunShaper(
      font,
      languageTag: languageTag,
    ).shape('fi'.runes.toList(), const LatinRules(), size: 10).clusters.length;
    expect(glyphs(null), 1); // One joined shape.
    expect(glyphs('TRK '), 2);
  });

  test('says which character it cannot draw, and where', () {
    Matcher failsAt(PdfTextError error, int codePoint, int index) => throwsA(
      isA<PdfTextException>()
          .having((e) => e.error, 'error', error)
          .having((e) => e.codePoint, 'codePoint', codePoint)
          .having((e) => e.index, 'index', index),
    );
    // A letter of old African writing.
    expect(
      () => shaper.shape(<int>[0x0628, 0x063B], const ArabicRules(), size: 10),
      failsAt(PdfTextError.missingGlyph, 0x063B, 1),
    );
    // A slash whose mirrored partner the font lacks.
    expect(
      () => shaper.shape(<int>[0x2215], const ArabicRules(), size: 10),
      failsAt(PdfTextError.missingGlyph, 0x2215, 0),
    );
    // The slash of fractions, and an accent typed on its own.
    for (final code in <int>[0x2044, 0x0301]) {
      expect(
        () => shaper.shape(<int>[0x31, code], const LatinRules(), size: 10),
        failsAt(PdfTextError.unsupportedCharacter, code, 1),
      );
    }
  });
}

List<int> _codePointsOf(ShapedRun run) => <int>[
  for (final cluster in run.clusters) ...cluster.codePoints,
];
