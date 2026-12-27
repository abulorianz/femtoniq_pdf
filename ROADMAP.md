# femtoniq_pdf — Roadmap

> `[x]` done with evidence, `[ ]` open. A release is published once all its
> items are done.

## Stage 0 — the smallest proof

- [x] One page with an Arabic and a Kurdish line, in real text.
- [x] Both lines read back from the file exactly, by our reader, Poppler and
      PDFium (`tool/check_sample.py`).
- [x] Shapes and places as HarfBuzz gives them (`tool/harfbuzz_expected.py`).
- [x] The ten Kurdish letters ڕ ڵ ۆ ێ ە ڤ گ چ پ ژ in every position: 32
      shapes.
- [x] Only the used letters of the font are kept.
- [x] The owner has looked at the page in two PDF readers, searched and
      copied (2026-12-25).

## Stage 1 — text

- [x] The bidirectional algorithm: all 861,948 cases of the official tests of
      Unicode 18.0.0 (`tool/bidi_conformance.dart`).
- [x] The Latin script: English, Turkish and Kurmanji, with the rules a font
      has for one language (`locl` and others).
- [x] Names, phone numbers and amounts in an Arabic or Kurdish line, read back
      exactly by our reader.
- [x] Vowel signs in other readers. The place of a sign is in the small font,
      so the pen never moves back. Of 400 lines of random letters and signs,
      PDFium read all exactly and Poppler 365 (2026-12-25); of 400 lines
      without signs, both read all.
- [x] More than one font on a line, such as a bold word. Letters join over the
      border of two fonts.
- [x] Every kind of layout rule (`GSUB` 1 to 8, `GPOS` 1 to 9). Amiri and
      Scheherazade New: 60,000 random lines, none drawn otherwise than by
      HarfBuzz (2026-12-25). A small font of our own tests the rules that
      these do not use.
- [x] Texts written in another way: marks apart from their letter, ready Arabic
      shapes and tabs. 216,276 texts compared with the normalization of Python:
      the same letters in all but 105, which hold the marks U+0340 or U+0341
      that Unicode gave up, and still give a typed error (2026-12-27).
- [ ] Fractions with U+2044, and the combining signs outside U+064B to U+0652
      and U+0670 that no letter holds. Until then they give a typed error.

What other readers do with a copied text, measured on 2026-12-25. Of 200
random lines in each font, with a sign on nearly every letter, this many came
out changed; without signs, none did in any of the three.

| Reader | Vazirmatn | Amiri | Scheherazade New |
| --- | --- | --- | --- |
| PDFium, the engine of Chrome | 0 | 0 | 0 |
| Poppler | 21 | 11 | 7 |
| pdf.js, the engine of Firefox | 200 | 200 | 200 |

Limits that stay, for now:

- pdf.js moves a sign at the end of a word to the other side of the space.
- PDFium swaps a sign at the end of a word with a colon or full stop right
  after it.
- A copied line of two directions has its parts in the reader's own order. In
  PDFium, `INV-1024` inside an Arabic line is found only by its parts. The
  other order helps PDFium and breaks pdf.js, so it is not used (decision 13).
- pdf.js puts the parts of an Arabic line in several fonts in the order they
  stand from left to right. Each word is found, unless its letters are in two
  fonts.
- Samsung Notes misses much in Arabic lines, whoever wrote the file (2026-12-26). On a
  page that Word wrote it marked 10 of the 25 places of the digit 5: `4,500` in a row
  with a Latin name, and not `5,500` in a row with an Arabic one, though both are written
  alike. One line was then written in six ways. Ours was the only one where it found the
  digit, and one with each letter on its own the only one where it found an Arabic word;
  none had both. So nothing is changed (decision 57). Microsoft Edge finds both in ours.
- Poppler's `pdftotext -layout` gives the letters of a word at a slant one by one. It
  does so with a slanted word that Chrome wrote, Latin too (2026-12-27). The search of
  Chrome and Microsoft Edge finds such a stamp.
- Not tried in Adobe Reader.

## 0.1.0 — writing

Published on 2026-12-25.

In four pull requests (decision 20).

1. Pages
   - [x] The API of writing: elements one after the other, each of which may
         hold others.
   - [x] Page size and margins, lines that break, rows and columns, new pages
         by themselves. 17,991 random texts at random widths in three fonts:
         none lost, changed or wider than its lines (2026-12-25).
   - [x] Pages written as a stream.
2. Tables
   - [x] Over many pages: repeated header, widths by share, in points or from
         the first rows, no row lost or repeated. Rows are asked for as they
         are written, and not kept.
   - [x] A number further down that is wider than those of the first 100 rows
         widens its column from a new page on, or has its room from the start
         when the app names the longest text.
3. Looks
   - [x] Header, footer, and "page 3 of 50" without holding the pages.
   - [x] Colours of texts, boxes and tables, and lines around them.
   - [x] PNG and JPEG pictures. All 15 kinds of PNG, with and without
         interlacing and transparency, and JPEG in all eight ways up: PDFium
         and Poppler show the dots that went in.
4. Numbers
   - [x] Speed, memory and size measured on 10,000 rows, and written down
         here (`tool/measure.dart`, 2026-12-25).

A table of four columns, right to left, with a header, lines and colours: a
serial number, an Arabic name with a Latin word, an amount and a date. Compiled
with `dart compile exe`, on a cloud server with two cores:

| Rows | Time before | Time now | Memory of the process | File |
| --- | --- | --- | --- | --- |
| 100 | 31 ms | 16 ms | 17 MB | 13,032 bytes |
| 1,000 | 255 ms | 114 ms | 17 MB | 81,110 bytes |
| 10,000 | 2,624 ms | 1,089 ms | 17 MB | 765,204 bytes |
| 100,000 | not measured | 11,207 ms | 18 MB | 7,663,579 bytes |

The files before and now are the same, byte for byte. So are the shapes of
56,337 random lines and 1,000 files of random text in five fonts. Not measured:
a browser, and the memory on a phone.

On a phone, a Samsung SM-A576B with Android 17, in a small app of our own built for
release with 0.5.0 and Flutter 3.50.4 (2026-12-26). The first time has the fonts read
anew, and the next is the shorter of two:

| Task | First | Next | Pages | File |
| --- | --- | --- | --- | --- |
| An invoice with a logo and a QR code | 27 ms | 17 ms | 1 | 21,626 bytes |
| A report of 1,000 rows | 214 ms | 198 ms | 33 | 95,120 bytes |
| A report of 10,000 rows | 2,051 ms | 2,048 ms | 323 | 852,067 bytes |
| Three charts | 8 ms | 8 ms | 1 | 13,294 bytes |
| Two files joined, with stamps | 22 ms | 21 ms | 4 | 94,209 bytes |
| The tables of a file of Word, read | 95 ms | 76 ms | 3 | |

The files are the same, byte for byte, as those made on a server, and so are the cells
that were read.

## 0.2.0 — reports

- [x] Title, logo, company details, date range, table, groups, subtotals,
      grand total, page totals, notes, page numbers.
- [x] Exact decimal amounts, and a total for each currency.
- [x] Examples: invoice, account statement, sales report, stock report.
- [x] Right-to-left and left-to-right pages from the same report code.
- [x] An example that writes the same data to Excel, with no dependency.

## 0.3.0 — reading

- [x] The structure of files of other programs: packed tables and objects, later
      changes, and every filter for data.
- [x] Files of other programs: page count and size, title and details, text
      in reading order with its places, pictures.
- [x] Locked files, with a password or without one when none is needed.
- [x] Damaged files are mended, with a clear sign that data may be lost or
      changed. Scanned pages are marked.
- [x] Files saved by several real programs, kept as tests.

Measured on 2026-12-26 on a server with two cores: 749 files that other programs
had left on it, 1,666 pages, with no page that failed. 97.8% of the words that
Poppler finds were found too; the rest is in tables of fonts and in formulas. The
325 pages of a table of 10,000 rows take 1.6 s and 20 MB.

## 0.4.0 — changing files

- [x] Merge, split, reorder and turn pages; add text, a picture or a stamp. Links
      and bookmarks lead to the same pages, and what is not kept is reported.
- [x] Tables as rows and cells, each with how sure it is, by lines and by
      alignment, and joined over pages. Never an invented cell.

Measured on 2026-12-26: 747 files that other programs had left on a server were
written anew. Up to six pages of each were drawn by PDFium before and after: no dot
had changed. qpdf found a fault in one, which has the same fault in the original.

Tables of 6 and 70 rows, printed by Chrome in six looks and by LibreOffice, were
compared cell by cell with what went in: all were the same.

The 335 pages of a table of 10,000 rows, on a server with two cores, take 5.8 s to be
found as one table, and 0.5 s to be written anew with a number drawn on each.

## 0.5.0 — charts, codes and links

- [x] Charts: bars (beside each other, stacked, as shares, across), lines, areas,
      circles, rings and points. Values are exact, and shares are 100% together.
- [x] QR codes, Code 128 and EAN-13.
- [x] Links to the web and to places of the file, and bookmarks.
- [x] Files saved by Word and Excel (Microsoft 365) among the tests: all cells are read
      as they were typed.

Measured on 2026-12-26: 243 QR codes of all kinds and lengths. 242 are the same dot by
dot as those of ReportLab, which cannot make the last one, and OpenCV read 236 back, the
last one among them. All 12 barcodes of Code 128 were read back with the table of
ReportLab, and OpenCV read the EAN-13 from the page.

## 1.0.0

- [x] 0.5.0 measured on a phone, in a small app of our own (2026-12-26).
- [x] Names gone through once (decision 55): three have new ones.
- [x] The old names taken out.
- [x] A stable API: every public name gone through, and what is only for the package
      itself hidden (decision 59).

After it: a real app, Mowalled, on a phone (decision 58).

## 1.1.0

What came up when Mowalled used 1.0.0.

- [x] Texts written in another way in Unicode are drawn (decision 60).
- [x] `font.missingIn(text)` (decision 61).
- [x] The white ground of a code hides no part of a line beside it. A table with a QR
      code right below it, on ten pages: PDFium drew the line thinner on all ten at 70 and
      at 150 dpi, and now on none (2026-12-27).

## Later

Keeping everything of a file that is changed, forms too (decision 46).

Reading the text of scanned pages (recognizing letters in pictures). Reading fax
and JPEG 2000 pictures.

Writing files with a password (AES-256), PDF/A, accessibility tags, forms, digital signatures, SVG, more languages.
