## 0.1.0-dev.1

Not published. The first proof:

- `encodePdfTextPage` writes one page of lines as real text, shaped with the font's own layout tables.
- Lines mix the Arabic and Latin scripts, numbers and punctuation, by the
  Unicode Bidirectional Algorithm. The first letter gives the direction of a
  line, or `PdfTextDirection` fixes it.
- Words with vowel signs can be searched and copied in other readers too.
- `encodePdfSpansPage` writes lines in several fonts, such as a bold word.
- Fonts may use every kind of layout rule, as Amiri and Scheherazade New do.
- `language` picks the rules a font has for one language, such as Turkish.
- Only the used letters of the font go into the file.
- `PdfFontException` and `PdfTextException`, with fixed codes, for a font or
  a text that cannot be written right.
