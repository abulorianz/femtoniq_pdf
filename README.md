# femtoniq_pdf

Read and write PDF files in pure Dart, with correct, searchable text, tables
and reports.

**This is the first proof, not a release.** It writes one page of Arabic and
Kurdish lines. The API will change; see the
[roadmap](https://github.com/abulorianz/femtoniq_pdf/blob/main/ROADMAP.md).

![An Arabic and a Kurdish line written by this package](https://raw.githubusercontent.com/abulorianz/femtoniq_pdf/main/screenshots/proof.png)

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
  lines: ['السلام عليكم', 'گوڵ و ژیان'],
);
```

`bytes` is the whole file. Saving or sharing it is the caller's job.

## What it does not do yet

- Lines hold letters of the Arabic script, vowel signs, spaces and simple
  punctuation. Digits, brackets and other scripts give a `PdfTextException`
  until the bidirectional algorithm is in.
- Words with vowel signs are drawn right, but some readers break them apart
  when copying.
- Fonts: static TrueType. No variable fonts and no CFF outlines.
