import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/shaping/unified_text.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_bold.dart';
import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);

  String unified(String text) =>
      String.fromCharCodes(unify(text.runes.toList()).codePoints);

  /// Texts as other programs write them, and the usual way to write them.
  const texts = <(String, String)>[
    ('\uFEFB', 'لا'),
    ('\uFE8D\uFEE0', 'ال'),
    ('\uFDF2', 'الله'),
    // The name Muhammad in ready shapes.
    ('\uFEE3\uFEA4\uFEE4\uFEAA', 'محمد'),
    ('\uFDFA', 'صلى الله عليه وسلم'),
    ('\uFB7A\uFBFF\uFB90', 'چیک'),
    ('ا\u0654حمد', 'أحمد'),
    ('ا\u0655يمان', 'إيمان'),
    ('ا\u0653منة', 'آمنة'),
    ('\uFE8D\u0654حمد', 'أحمد'),
    ('S\u0327ukru', 'Şukru'),
    ('I\u0307stanbul', 'İstanbul'),
    ('Kurmanci\u0302', 'Kurmancî'),
    ('أحمد\tعلي', 'أحمد علي'),
  ];

  test('a text written in another way is drawn as usual', () {
    expect(
      textsOf(
        writeLines(<String>[for (final (typed, _) in texts) typed], font: font),
      ).single,
      <String>[for (final (_, usual) in texts) usual],
    );
    for (final (typed, usual) in texts) {
      expect(
        writeLines(<String>[typed], font: font),
        writeLines(<String>[usual], font: font),
        reason: usual,
      );
    }
  });

  test('a letter takes each mark that it can hold, in any order', () {
    for (final (typed, joined) in const <(String, String)>[
      ('a\u0323\u0302', '\u1EAD'),
      ('a\u0302\u0323', '\u1EAD'),
      // The letter holds one of the two already.
      ('\u00E2\u0323', '\u1EAD'),
      ('u\u0308\u0304', '\u01D6'),
      // The first one stands between the letter and the second.
      ('a\u0304\u0302', '\u0101\u0302'),
      ('x\u0327', 'x\u0327'),
      // A vowel sign does not.
      ('ا\u064E\u0654', 'أ\u064E'),
    ]) {
      expect(unified(typed), joined);
    }
  });

  test('the rest stays as it was typed', () {
    for (final text in const <String>[
      'مُحَمَّد',
      // Unicode would put these two signs the other way around.
      'ب\u0651\u064E',
      'ﬁ ½ ² Å Ω', // Not only Arabic has ready shapes.
      'Şükrü 1,250',
    ]) {
      expect(unified(text), text);
    }
  });

  test('a mark in another font joins its letter', () {
    final bold = PdfTextStyle(font: PdfFont.parse(vazirmatnBold));
    final bytes = writePdf(<PdfElement>[
      PdfText.spans(<PdfTextSpan>[
        const PdfTextSpan('ا'),
        PdfTextSpan('\u0654حمد', style: bold),
      ]),
    ], font: font);
    expect(textsOf(bytes).single, <String>['أحمد']);
  });

  test('a fault has the place where it was typed', () {
    for (final (text, index) in const <(String, int)>[
      ('\uFDFA 漢', 2),
      ('S\u0327u\n漢', 4),
      ('ا\u0654\t漢', 3),
    ]) {
      expect(
        () => writeLines(<String>[text], font: font),
        throwsA(isA<PdfTextException>().having((e) => e.index, 'index', index)),
        reason: text,
      );
    }
  });
}
