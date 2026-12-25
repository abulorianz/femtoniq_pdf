## 0.1.0-dev.1

Not published. The first proof:

- `encodePdfTextPage` writes one page of Arabic and Kurdish lines as real
  text, shaped with the font's own layout tables.
- Only the used letters of the font go into the file.
- `PdfFontException` and `PdfTextException`, with fixed codes, for a font or
  a text that cannot be written right.
