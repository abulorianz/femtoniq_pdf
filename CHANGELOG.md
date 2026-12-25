## 0.1.0

The first release. It writes PDF files:

- `PdfDocumentWriter` writes elements one below the other, on as many pages as
  they take. A full page goes out at once and is not kept.
- `PdfText`, `PdfRow`, `PdfColumn`, `PdfPadding` and `PdfSpace`, with page
  formats, margins, text styles and spans in several fonts and sizes.
- `PdfTable` goes on over many pages, with its header on each. Columns are as
  wide as they are told, or as what is in them, and widen for a number that
  needs it.
- A header and a footer on each page, with its number and how many there are.
- `PdfColor` for texts, `PdfBox` with a ground and a border, `PdfDivider`, and
  `PdfTableLook` for the lines and colours of a table. By default there is a
  line around each cell, and every second row is light blue. Each line and
  colour can be changed.
- `PdfPicture` shows PNG and JPEG pictures. A picture is in the file once.
- Lines break at spaces, and long words between letters. A number is drawn
  smaller, never cut or broken.
- Text is real text, shaped with the font's own layout tables. Fonts may use
  every kind of layout rule.
- Lines mix the Arabic and Latin scripts, numbers and punctuation, by the
  Unicode Bidirectional Algorithm. The first letter gives the direction of a
  paragraph, or `PdfTextDirection` fixes it.
- Words with vowel signs can be searched and copied in other readers too.
- `language` picks the rules a font has for one language, such as Turkish.
- Only the used letters of the font go into the file.
- `PdfFontException`, `PdfTextException` and `PdfImageException`, with fixed
  codes, for what cannot be written right.
