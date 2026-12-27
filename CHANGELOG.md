## 1.1.0

Texts from other programs, and a check before a file is written. What worked in 1.0.0
works as before.

- A text that is written in another way in Unicode, such as one copied from an old file,
  is drawn as usual, where it threw `unsupportedCharacter`:
  - A mark typed apart from its letter joins it: `ا` and U+0654 are `أ`, and `S` and
    U+0327 are `Ş`.
  - The ready shapes of Arabic letters, U+FB50 to U+FDFF and U+FE70 to U+FEFC, are the
    letters themselves: U+FEFB is `لا`.
  - A tab is a space.

  A search finds the usual letters, and a copy gives them. The order of vowel signs stays
  as it was typed.
- `font.missingIn(text)` gives every character that cannot be drawn, as a
  `PdfMissingCharacter` with its place and the reason, before a file is begun.
- The white ground of a `PdfQrCode` or a `PdfBarcode` is behind the lines of the page.
  Right below a table it could make the last line look thinner.
- Reading: U+FDFA and U+FDFB, which hold several words, have spaces between them.
- A `PdfTextException` for a text of several lines in a column that fits what is in it
  counts its `index` from the start of the text, and not of the line.

## 1.0.0

The API is stable. What an app uses from here on works in every 1.x version.

- The three names that 0.5.0 replaced are gone:

  | Gone | Use |
  | --- | --- |
  | `PdfEditor.turn` | `PdfEditor.rotate` |
  | `PdfDetails` | `PdfFileDetails` |
  | `PdfLine` | `PdfLineStyle` |

  `PdfDetails` was missing in 0.5.0 already, by mistake.
- What was only for the package itself can no longer be seen: the tables and glyphs of
  a `PdfFont`, `PdfImage.stored`, `PdfFileDetails.of`, `PdfQrCorrection.mark`, and
  `alignIn`, `amountOf`, `cellText` and `amountsIn` of reports.
- A `PdfPage` that an app makes up for its tests takes `tables` in place of `findTables`.
- The files that are written are the same as those of 0.5.0.

## 0.5.0

Charts, codes and links. What worked in 0.4.1 works as before, but three names are now
other ones. The old ones still work in this version, with a warning:

| Old | New |
| --- | --- |
| `PdfEditor.turn` | `PdfEditor.rotate` |
| `PdfDetails` | `PdfFileDetails` |
| `PdfLine` | `PdfLineStyle` |

- Charts, in `package:femtoniq_pdf/charts.dart`: `PdfBarChart`, `PdfLineChart`,
  `PdfPieChart` and `PdfScatterChart`. Bars stand beside each other, on each other or
  as shares, upright or across, with lines over them. Areas can be stacked, and a circle
  can be a ring. Values are exact texts, and are written where there is room.
- `PdfQrCode` and `PdfBarcode`, in `package:femtoniq_pdf/codes.dart`. What a scanner
  could not read is a `PdfCodeException`.
- `PdfLink` to the web, a telephone number or a `PdfPlace` of the file, and
  `PdfBookmark` for the list of contents beside the pages.
- Tables without lines, as Excel writes them: a name that nearly touches the number
  beside it is a cell of its own. Until now the two could be one.
- A header or footer without a colour of its own is black. Until now it could take the
  colour of the last text on the page.

## 0.4.1

- A stamp whose margins leave less than half of the page stands where they put it.
  In 0.4.0 the margins were made smaller, even when the stamp had room.
- The README starts with pictures of what the package does, and a few lines of code
  for each task, and names all five languages: Arabic, Kurdish Sorani, Kurdish
  Kurmanji, Turkish and English.

## 0.4.0

Changing files, and reading tables. What worked in 0.3.0 works as before, but
`PdfPage` no longer has a `const` constructor.

- `PdfEditor`, in `package:femtoniq_pdf/editor.dart`, makes a new file from pages
  of others: join, split, reorder, remove and turn.
- `PdfStamp` draws any element on pages that are there, above or behind what they
  show, at any angle and as pale as asked. `PdfStamp.each` makes another one for
  each page, such as its number.
- Links and bookmarks lead to the same pages in their new places. Notes and hidden
  layers stay. What is filled in a form becomes a part of the page.
- `PdfEditResult.losses` says what is not kept, such as a digital signature.
- A locked file is only written without its lock with `allowsUnlocking: true`.
- `PdfPage.tables` finds tables by their lines, or by how the text is aligned.
  Each `PdfFoundCell` says how sure it is, and why.
- `PdfFile.readTables` joins tables that go on over pages.
- `PdfFile.isLocked`.

## 0.3.0

Reading. 0.2.0 was not published on its own, and is in this version.

- `openPdf`, in `package:femtoniq_pdf/reader.dart`, opens files of any program,
  with packed tables and later changes, and `PdfFile.readPage` reads a page.
- Text line by line in reading order, with places, and the words of each line when
  they are asked for. Letters that cannot be read are counted, with the reason.
- Files locked with RC4, AES-128 and AES-256, with the password of the user or the
  owner, or with none when none is needed.
- Damaged files are mended where they can be, and `PdfFile.repairs` says so.
- Pictures as PNG or JPEG files, and pages that are only scanned.
- The title, the author, the dates and other details.
- Files never throw. Each failure has a fixed code, and there are limits.

## 0.2.0

Reports with exact amounts. What worked in 0.1.0 works as before.

- Reports, in `package:femtoniq_pdf/reports.dart`. `PdfReport` has a header with
  a logo, company, title, period and details, a table, totals, notes and page
  numbers. Its parts can also stand in a document of the app.
- `PdfAmount` and `PdfCurrency`: exact amounts, written with commas and the
  decimals of their currency. A wrong one is a `PdfAmountException`.
- A total for each currency, and other lines such as a discount.
- `PdfReportGroup`: rows below a name, with subtotals.
- A total or subtotal that is not the sum of its rows is a `PdfTotalException`
  with both numbers. `checksTotals: false` turns the check off.
- `PdfPageTotals`: the sum of each page, or a sum carried forward to the next.
- `PdfReportStyle`: fonts, colours, the padding of cells, and the room above
  groups and totals. Each can be changed. A report is green by default, with the
  new `PdfTableLook.greenLedger`.
- `PdfReportWords` for Arabic and English, and for other languages of the app.
  They also turn the page to the right or left.
- Examples: an invoice, an account statement, a sales report and a stock
  report, and one that writes the same data to Excel.
- `PdfTable.styled`: rows with a ground and a style of their own, cells over
  several columns, and rows at the foot of the table. `staysWithNext` keeps two
  rows on one page, `spaceAbove` keeps them apart, and `PdfTablePageRows` adds
  rows where a page ends.
- `PdfText.isWhole` keeps a text such as `1,250 IQD` on one line.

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
