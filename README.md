# femtoniq_pdf

Read and write PDF files in pure Dart, with correct, searchable text, tables
and reports.

**This is an early stage, not a release.** It writes one page of lines, in any
mix of the Arabic and Latin scripts. The API will change; see the
[roadmap](https://github.com/abulorianz/femtoniq_pdf/blob/main/ROADMAP.md).

![Lines in five languages, and mixed ones, written by this package](https://raw.githubusercontent.com/abulorianz/femtoniq_pdf/main/screenshots/proof.png)

Created by [abu_lorianz](https://github.com/abulorianz) at
[FEMTONIQ](https://femtoniq.com).

## Why

The Kurdish letters ڕ ڵ ێ ە have no ready joined forms in Unicode, so a
package that swaps letters for those forms cannot draw them right. This one
follows the layout tables inside the font instead, and what it writes stays
text that can be searched and copied.

## Use

```dart
import 'package:femtoniq_pdf/femtoniq_pdf.dart';

final font = PdfFont.parse(fontBytes); // Any TrueType font you may embed.
final bytes = encodePdfTextPage(
  font: font,
  lines: ['السلام عليكم', 'گوڵ و ژیان', 'شركة ABC، رقم 0770'],
);
```

`bytes` is the whole file. Saving or sharing it is the caller's job.

A line starts from the side its first letter asks for. An Arabic invoice may
have lines that start with a Latin name, so it fixes the direction:

```dart
encodePdfTextPage(
  font: font,
  lines: ['ABC للتجارة'],
  direction: PdfTextDirection.rightToLeft,
);
```

For a bold word, give the line in spans, each with its font:

```dart
encodePdfSpansPage(
  lines: [
    [PdfTextSpan('المجموع: ', font), PdfTextSpan('1,250,000', boldFont)],
  ],
);
```

By the Unicode rules, a number with spaces in it, such as a phone number, is
read group by group from the right inside an Arabic line. Put it between
U+2066 and U+2069 to keep it whole: `'الهاتف: \u2066+964 770 123 4567\u2069'`.

## What it does not do yet

- Scripts other than Arabic and Latin give a `PdfTextException`, and so do
  accents typed apart from their letter.
- A copied line of two directions comes out in the order the reader chooses.
  Each word and number is found, but Chrome finds `INV-1024` inside an Arabic
  line only by its parts.
- Firefox copies a vowel sign at the end of a word to the wrong side of the
  space after it. Text without vowel signs comes out right.
- Fonts: static TrueType. No variable fonts and no CFF outlines.
