import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);

  List<(String, int, PdfTextError)> missing(
    String text,
  ) => <(String, int, PdfTextError)>[
    for (final one in font.missingIn(text)) (one.text, one.index, one.error),
  ];

  const unsupported = PdfTextError.unsupportedCharacter;

  test('gives every character that cannot be drawn, with its place', () {
    expect(missing('أحمد 😀'), <(String, int, PdfTextError)>[
      ('😀', 5, unsupported),
    ]);
    expect(
      missing('漢 أحمد 😀\nعلي \u063B ab 😀'),
      <(String, int, PdfTextError)>[
        ('漢', 0, unsupported),
        ('😀', 7, unsupported),
        // A letter of old African writing.
        ('\u063B', 13, PdfTextError.missingGlyph),
        ('😀', 18, unsupported),
      ],
    );
    // Text forced against its own direction.
    expect(missing('a\u202Eb'), <(String, int, PdfTextError)>[
      ('\u202E', 1, unsupported),
    ]);
  });

  test('gives nothing for a text that can be drawn', () {
    for (final text in const <String>[
      '',
      'مُحَمَّد (ABC) 1,250\nŞükrü',
      '\uFEFB ا\u0654حمد S\u0327ukru\tعلي',
    ]) {
      expect(font.missingIn(text), isEmpty, reason: text);
    }
  });

  test('says of each character what writing it does', () {
    var refused = 0;
    for (final direction in PdfTextDirection.values) {
      for (var code = 0x20; code < 0x2C00; code++) {
        final text = 'ا${String.fromCharCode(code)}';
        PdfTextException? fault;
        try {
          writeLines(<String>[text], font: font, direction: direction);
        } on PdfTextException catch (exception) {
          fault = exception;
        }
        final found = font.missingIn(text, direction: direction);
        expect(
          found.map((it) => (it.error, it.codePoint, it.index)),
          <(PdfTextError, int?, int?)>[
            if (fault != null) (fault.error, fault.codePoint, fault.index),
          ],
          reason: '${code.toRadixString(16)} ${direction.name}',
        );
        if (fault != null) refused++;
      }
    }
    expect(refused, greaterThan(1000));
  });

  test('has a text for the log', () {
    expect(
      '${font.missingIn('😀').single}',
      'PdfMissingCharacter(unsupportedCharacter): U+1F600 at 0',
    );
  });
}
