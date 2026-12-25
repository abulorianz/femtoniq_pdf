import 'package:femtoniq_pdf/src/bidi/bidi_class.dart';
import 'package:femtoniq_pdf/src/bidi/bidi_levels.dart';
import 'package:femtoniq_pdf/src/bidi/drawn_line.dart';
import 'package:test/test.dart';

import 'bidi_samples.dart';

void main() {
  // The whole official test, 861,948 cases, is run by
  // tool/bidi_conformance.dart in CI.
  test('gives the levels and the order of the official samples', () {
    expect(bidiSamples.length, greaterThan(700));
    for (final sample in bidiSamples) {
      final [codes, asked, paragraph, levels, order] = sample.split(';');
      final codePoints = <int>[
        for (final code in codes.split(' ')) int.parse(code, radix: 16),
      ];
      final classes = codePoints.map(BidiClass.of).toList();
      final found = resolveBidi(
        classes,
        codePoints: codePoints,
        paragraph: asked == '2' ? null : int.parse(asked),
      );
      final shown = <String>[
        for (final (i, level) in found.levels.indexed)
          classes[i].isRemoved ? 'x' : '$level',
      ];
      final visible = visualOrder(
        found.levels,
      ).where((i) => !classes[i].isRemoved);
      expect('${found.paragraph}', paragraph, reason: sample);
      expect(shown.join(' '), levels, reason: sample);
      expect(visible.join(' '), order, reason: sample);
    }
  });

  test('knows classes, mirrors and brackets', () {
    expect(BidiClass.of(0x41), BidiClass.l);
    expect(BidiClass.of(0x06B5), BidiClass.al);
    expect(BidiClass.of(0x35), BidiClass.en);
    expect(BidiClass.of(0x10FFFF), BidiClass.bn);
    expect(mirrorOf(0x28), 0x29);
    expect(mirrorOf(0x41), 0x41);
    expect(bracketOf(0x28), (partner: 0x29, opens: true));
    expect(bracketOf(0x3C), isNull);
  });

  group('reads a drawn line back', () {
    /// What is seen from left to right when [text] is drawn.
    List<String> drawn(String text, int paragraph) {
      final typed = text.runes.toList();
      final levels = resolveBidi(
        typed.map(BidiClass.of).toList(),
        codePoints: typed,
        paragraph: paragraph,
      ).levels;
      return <String>[
        for (final i in visualOrder(levels))
          String.fromCharCode(levels[i].isOdd ? mirrorOf(typed[i]) : typed[i]),
      ];
    }

    for (final text in <String>[
      'شركة ABC للتجارة، رقم 07701234567',
      'فاتورة رقم INV-1024',
      'الخصم 15% من [السعر] = 1,250',
      'کۆی گشتی: 1,250,000 دینار (Total)',
      'Hello (test) 123',
      '1,250.75',
      '',
    ]) {
      test(text, () {
        final paragraph = text.contains(RegExp('[\u0600-\u06FF]')) ? 1 : 0;
        expect(typedTextOf(drawn(text, paragraph)), text);
      });
    }
  });

  test('takes the likelier of two texts that look the same', () {
    // Typed as `1024-INV`, this line is drawn just so too.
    final seen =
        'INV-1024 ${String.fromCharCodes('رقم'.runes.toList().reversed)}';
    expect(typedTextOf(seen.split('')), 'رقم INV-1024');
  });

  test('a very long line of brackets and controls takes no time', () {
    final watch = Stopwatch()..start();
    for (final code in <int>[0x28, 0x2067, 0x2068, 0x202B, 0x200D, 0x0627]) {
      final codePoints = List<int>.filled(100000, code);
      final classes = codePoints.map(BidiClass.of).toList();
      visualOrder(resolveBidi(classes, codePoints: codePoints).levels);
    }
    expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
  });
}
