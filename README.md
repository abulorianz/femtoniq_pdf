# femtoniq_pdf

Write, read and change PDF files in pure Dart, with correct, searchable text in five
languages: **Arabic, Kurdish Sorani, Kurdish Kurmanji, Turkish and English**. One line
can mix them.

![Six pages: text in five languages, an invoice, charts, codes, an invoice with a stamp, and a page whose tables are found](https://raw.githubusercontent.com/abulorianz/femtoniq_pdf/main/screenshots/overview.png)

| You want to | Use | From |
| --- | --- | --- |
| Write pages of text, tables and pictures | `PdfDocumentWriter` | `femtoniq_pdf.dart` |
| Write an invoice, a statement or a report with checked totals | `PdfReport` | `reports.dart` |
| Draw bars, lines, areas and circles | `PdfBarChart` and others | `charts.dart` |
| Add a QR code or a barcode | `PdfQrCode`, `PdfBarcode` | `codes.dart` |
| Add links and bookmarks | `PdfLink`, `PdfBookmark` | `femtoniq_pdf.dart` |
| Read the text and pictures of any PDF file | `openPdf`, `readPage` | `reader.dart` |
| Read its tables as rows and cells | `readTables` | `reader.dart` |
| Join, split, reorder and turn pages | `PdfEditor` | `editor.dart` |
| Draw "paid", a logo or page numbers on a file | `PdfStamp` | `editor.dart` |

There is no native code, so it runs in Flutter apps, on servers and on the web. What
comes next is on the
[roadmap](https://github.com/abulorianz/femtoniq_pdf/blob/main/ROADMAP.md). The API is
stable: what an app uses works in every 1.x version. An error, a kind of loss or another
enum may get new values, so give a `switch` over one a case for the rest.

Created by [abu_lorianz](https://github.com/abulorianz) at
[FEMTONIQ](https://femtoniq.com).

## Why

The Kurdish letters ڕ ڵ ێ ە have no ready joined forms in Unicode, so a
package that swaps letters for those forms cannot draw them right. This one
follows the layout tables inside the font instead, and what it writes stays
text that can be searched and copied.

How well a search works is also up to the program that shows the file. Samsung Notes
misses words and numbers in Arabic lines, in files from Microsoft Word too. Microsoft
Edge finds them.

## Start

```sh
dart pub add femtoniq_pdf
```

The package has no font in it. Give it the bytes of a `.ttf` file that has the
letters you need, such as [Vazirmatn](https://github.com/rastikerdar/vazirmatn). In
Flutter, list the file under `assets` in your `pubspec.yaml`, and:

```dart
import 'package:flutter/services.dart';
import 'package:femtoniq_pdf/femtoniq_pdf.dart';

Future<PdfFont> loadFont(String path) async =>
    PdfFont.parse(Uint8List.sublistView(await rootBundle.load(path)));
```

Elsewhere it is `PdfFont.parse(File('Vazirmatn-Regular.ttf').readAsBytesSync())`. Load
a font once and keep it. Then each task is a few lines:

**Write a file**

```dart
final normal = PdfTextStyle(font: font);
final bytes = PdfBytes();
PdfDocumentWriter(bytes, style: normal)
  ..add(PdfText('السلام عليكم'))
  ..close();
await File('hello.pdf').writeAsBytes(bytes.takeBytes());
```

**Read a file, and its tables**

```dart
if (openPdf(fileBytes) case PdfReadSuccess(value: final file)) {
  for (final table in file.readTables().tables) {
    print(table.texts); // [[المادة, المبلغ], [شاشة, 325,000]]
  }
}
```

**Join two files and stamp the first page**

```dart
final joined = PdfBytes();
final result = (PdfEditor()
      ..add(invoice)
      ..add(terms)
      ..stamp(PdfStamp(PdfText('مدفوع'), style: normal, angle: 20), pages: [0]))
    .write(joined);
print(result.losses); // What could not be kept, such as a signature.
```

The sections below go through each of them.

## Write

![A page in five languages and an invoice, written by this package](https://raw.githubusercontent.com/abulorianz/femtoniq_pdf/main/screenshots/proof.png)

```dart
import 'package:femtoniq_pdf/femtoniq_pdf.dart';

final normal = PdfTextStyle(font: PdfFont.parse(fontBytes)); // A .ttf file.
final bold = normal.copyWith(font: PdfFont.parse(boldFontBytes));

final bytes = PdfBytes();
PdfDocumentWriter(
  bytes,
  style: normal,
  direction: PdfTextDirection.rightToLeft,
)
  ..add(PdfText('فاتورة', style: bold, align: PdfTextAlign.center))
  ..add(
    PdfTable.text(
      columns: const [
        PdfTableColumn(),
        PdfTableColumn(width: PdfWidth.fit(), align: PdfTextAlign.end),
      ],
      header: ['المادة', 'المبلغ'],
      headerStyle: bold,
      rows: [
        ['شركة ABC للتجارة', '125,000.50'],
      ],
    ),
  )
  ..close();
final file = bytes.takeBytes();
```

Each element goes below the one before it, and on to new pages by itself.
Elements hold others: `PdfColumn`, `PdfRow`, `PdfPadding` and `PdfTable`. A row
stays whole on one page if it fits on one, and a table shows its header on each.

A column takes a share of the room, a width in points, or, with `PdfWidth.fit`,
as much as its header and first 100 rows need. A table asks for its rows one by
one, so they can come from a `sync*` function and need not all be in memory.

A longer number after those rows, such as a serial number that grows, widens the
column from a new page on. To have one width all the way, name the longest text:
`PdfWidth.fit(longest: '10,000')`.

A header and a footer know the number of their page and how many there are:

```dart
PdfDocumentWriter(
  bytes,
  style: normal,
  footer: (page) => PdfText('صفحة ${page.number} من ${page.count}'),
)
```

Texts have a `color`, and `PdfBox` gives an element a ground and a border.
`PdfTableLook` has the lines and colours of a table. Without one, a table is a
`ledger`: a line around each cell, and every second row light blue. There are
also `lined`, `grid`, `striped` and `plain`. Change one, or make your own:

```dart
look: PdfTableLook.ledger.copyWith(headerFill: const PdfColor(0xFFE8CC)),
```

`PdfPicture(PdfImage.parse(bytes), width: 60)` shows a PNG or JPEG picture, and
keeps its shape and transparency.

A full page is written at once and not kept. For a long file, give the
`openWrite()` of a `File` in place of `PdfBytes`, so that it never stands in
memory as a whole.

Without a `direction`, each paragraph starts from the side its first letter asks
for. An Arabic invoice may have lines that start with a Latin name, so it fixes
the direction, and the first child of a row then stands at the right.

Lines break at spaces, and a word longer than its line between two letters. A
number is never cut or broken: the text is drawn smaller, down to seven tenths
of its size, and then `add` throws a `PdfTextException`. What it throws for
leaves nothing on the page.

For a bold word, give a text in spans:

```dart
PdfText.spans([
  const PdfTextSpan('المجموع: '),
  PdfTextSpan('1,250,000', style: bold),
])
```

By the Unicode rules, a number with spaces in it, such as a phone number, is
read group by group from the right inside an Arabic line. Put it between
U+2066 and U+2069 to keep it whole: `'الهاتف: \u2066+964 770 123 4567\u2069'`.

**Texts from other programs.** One letter can be written in several ways in Unicode, and
old files have some of them. A mark typed apart from its letter joins it (`ا` and U+0654
are `أ`), the ready shapes of Arabic letters are the letters themselves (U+FEFB is `لا`),
and a tab is a space. The file holds the usual letters, so a search finds them.

To know before you begin a file whether a font can draw a text, ask it:

```dart
final missing = font.missingIn('أحمد 😀');
for (final one in missing) {
  print('${one.text} at ${one.index}: ${one.error.name}');
}
```

It gives every character that `add` would throw for, and nothing when all can be drawn.

**Links and bookmarks.** Any element can be a link, and any can be a bookmark, which
readers show beside the pages:

```dart
pdf
  ..add(PdfLink('https://example.com', PdfText('الموقع', style: blue)))
  ..add(PdfLink.toPlace('terms', PdfText('الشروط'))) // It may come later.
  ..add(PdfBookmark('الشروط', PdfText('الشروط', style: bold), name: 'terms'));
```

A `level` puts a bookmark below the one before it. A link to a name that is not in the
file is an error when it is closed.

## Reports

![A sales report in Arabic and an invoice in English](https://raw.githubusercontent.com/abulorianz/femtoniq_pdf/main/screenshots/reports.png)

A `PdfReport` puts together a header, a table, totals, notes and page numbers:

```dart
import 'package:femtoniq_pdf/reports.dart';

PdfReport(
  header: const PdfReportHeader(
    title: 'فاتورة بيع',
    company: 'ABC للتجارة',
    details: [PdfReportDetail('رقم الفاتورة', 'INV-1024')],
  ),
  columns: const [
    PdfReportColumn('المادة'),
    PdfReportColumn.number('الكمية'),
    PdfReportColumn.amount('المبلغ', currency: PdfCurrency.iqd),
  ],
  rows: const [
    PdfReportRow(['شاشة 27 بوصة', '4', '1300000']),
  ],
  totals: const [
    PdfReportTotal(['1300000'], PdfCurrency.iqd),
    PdfReportTotal.line('الخصم', ['-50000'], PdfCurrency.iqd),
  ],
  style: PdfReportStyle(text: normal, strong: bold),
  words: PdfReportWords.arabic,
).write(bytes);
```

Amounts are exact texts such as `1300000`, never a `double`. The report writes
`1,300,000`, with the decimals of the currency: `PdfCurrency.iqd` has none and
`PdfCurrency.usd` two. Others are made with `PdfCurrency('EUR')`. An amount with
more decimals than that throws a `PdfAmountException`, and is never rounded.

The totals are those of the app. The report adds up the rows too, and throws a
`PdfTotalException` with both numbers if they differ; `checksTotals: false` turns
this off. A `PdfReportTotal.line`, such as a discount, is not checked. Mark a
column whose sum means nothing, such as a price or a balance, with
`isSummed: false`. In a long report pages are written before the last row is
added up, so delete the file after an error.

For several currencies, name one in each row, `PdfReportRow(cells, currency:
PdfCurrency.usd)`, and give a total for each.

Rows may come in groups, each with a name and its own subtotals:

```dart
groups: [
  PdfReportGroup('بغداد', baghdadRows, subtotals: [
    PdfReportTotal(['750000'], PdfCurrency.iqd),
  ]),
],
```

`pageTotals: PdfPageTotals.ofPage` ends each page of a long report with the sum of
its rows, and `PdfPageTotals.carriedForward` with the sum so far, which starts the
next page too.

The room between groups and above totals, the padding of the cells and the
colours are in the `PdfReportStyle`. A report is green when you name no colours:

```dart
style.copyWith(
  groupSpace: 16, // Above the name of a group.
  subtotalSpace: 4,
  pageTotalSpace: 8,
  totalSpace: 16,
  totalFill: const PdfColor(0xFFE8CC),
  cellPadding: const PdfInsets.symmetric(horizontal: 8, vertical: 4),
)
```

With `PdfReportWords.english` the same report starts from the left. Change a word
with `copyWith`, or make a `PdfReportWords` for another language.

`addTo` puts a report into a `PdfDocumentWriter` of your own, and
`PdfReportHeader.toElement` gives the header alone. For a line of totals in a
table of your own, `PdfTable.styled` takes rows with a ground and wide cells.

A chart or a code goes above or below the table, in `beforeTable` and `afterTable`.

Four reports in Arabic and English are in
[`example/reports`](https://github.com/abulorianz/femtoniq_pdf/tree/main/example/reports):
an invoice, an account statement with sums carried forward, a sales report with
groups in two currencies, and a stock report on a wide page.
[`example/excel`](https://github.com/abulorianz/femtoniq_pdf/tree/main/example/excel)
writes the same data to a PDF report and, with
[`femtoniq_xlsx`](https://pub.dev/packages/femtoniq_xlsx), to an Excel file.

## Charts

![Bars, lines, areas, circles and points in Arabic](https://raw.githubusercontent.com/abulorianz/femtoniq_pdf/main/screenshots/charts.png)

```dart
import 'package:femtoniq_pdf/charts.dart';

pdf.add(
  PdfBarChart(
    title: 'مبيعات الفروع',
    labels: ['كانون الثاني', 'شباط', 'آذار'],
    series: [
      PdfChartSeries('بغداد', ['1250000', '980000', '1410000']),
      PdfChartSeries('البصرة', ['640000', null, '720000']), // None in February.
    ],
  ),
);
```

| Chart | For | Options |
| --- | --- | --- |
| `PdfBarChart` | Comparing | `grouping`: beside each other, stacked or shares. `isHorizontal` for long names. `lines` for a target |
| `PdfLineChart` | Change over time | `area`: filled or stacked. `startsAtZero` |
| `PdfPieChart` | Parts of a whole | `hole: 0.6` for a ring |
| `PdfScatterChart` | How two numbers go together | `acrossTitle`, `upTitle` |

Values are exact texts, as in reports. They are written on the chart where all have
room: `PdfChartValues.always` and `never` change that. Shares are rounded so that they
are 100% together. In a document from right to left, the first label is at the right.

`PdfChartLook` has the colours, green first, the lines and the texts. There are eight
colours, chosen so that people who do not see all of them can tell neighbours apart. They
are not used twice: name more for more series.

## Codes

```dart
import 'package:femtoniq_pdf/codes.dart';

pdf
  ..add(PdfQrCode('https://example.com/pay/INV-1024', size: 90))
  ..add(PdfBarcode.code128('INV-1024'))
  ..add(PdfBarcode.ean13('629104150021')); // The last digit is worked out.
```

Each has the empty room around it that scanners need. One that is too long, or too wide
for its place to be scanned, throws a `PdfCodeException`. For a QR code with a logo over
its middle take `PdfQrCorrection.high`, and try it with a phone.
[`example/charts.dart`](https://github.com/abulorianz/femtoniq_pdf/blob/main/example/charts.dart)
has every chart, and codes and links.

## Read

```dart
import 'package:femtoniq_pdf/reader.dart';

switch (openPdf(bytes, password: password)) { // The password may be null.
  case PdfReadSuccess(value: final file):
    print(file.details.title);
    for (var i = 0; i < file.pageCount; i++) {
      if (file.readPage(i) case PdfReadSuccess(value: final page)) {
        print(page.text.text);
        for (final line in page.text.lines) {
          line.left; // In points, from the left and the bottom of the page.
          line.words; // Each with its place, worked out when you ask for it.
        }
      }
    }
  case PdfReadFailure(:final error):
    // A fixed code, such as PdfReadError.passwordNeeded.
}
```

Arabic comes out as it was typed, also from files that keep the shapes of the
letters in place of the letters. Columns of running text come one after the other,
and the cells of a table row by row.

**Locked files.** Many files, such as bank statements, are locked but open without
asking, and need no password here either. Others give `passwordNeeded` or
`wrongPassword`.

**Damaged files** never throw. They are mended as far as they can be, and
`file.repairs` says what was done. **When it is not empty, something may be missing
or changed**: say so to the person, and do not trust the amounts without a look at
the original.

**Letters that cannot be read** are `\uFFFD` in the text. `page.text.unreadable`
says how many there are, in which font, and why: the font does not say which
letters it draws, its codes are not known, or it is damaged.

**Scanned pages** have `page.isScanned`, and their picture. The package does not
recognize letters in pictures yet. If the scanner added its own text, that is read.

**Pictures** are in `page.pictures` with their places. `picture.read()` gives a JPEG
as it is in the file, and any other as a PNG.

**Tables** are in `page.tables`. `file.readTables()` gives those of the whole file,
and joins a table that goes on over several pages:

```dart
for (final table in file.readTables().tables) {
  for (final row in table.rows) {
    row.page; // The index of its page.
    for (final cell in row.cells) {
      print('${cell.column}: ${cell.text}');
      if (cell.confidence == PdfCellConfidence.weak) {
        print(cell.doubts); // Compare this one with the page.
      }
    }
  }
}
```

![A page of another program with its cells coloured by how sure they are, and the texts that are read](https://raw.githubusercontent.com/abulorianz/femtoniq_pdf/main/screenshots/tables.png)

A cell is `certain` when lines are drawn around it, and `likely` when it was found by
how the text is aligned. It is `weak` when something does not fit, such as a text that
runs into the next cell. The first column is the one that reading starts from, so it is
at the right in an Arabic table. `table.texts` has only the texts, row by row.

`PdfReadLimits` stops files that were made to fill the memory. A read is
synchronous; run a long one with `Isolate.run`.
[`example/read.dart`](https://github.com/abulorianz/femtoniq_pdf/blob/main/example/read.dart)
shows all of it.

## Change

![Two files joined into one, with stamps on their pages](https://raw.githubusercontent.com/abulorianz/femtoniq_pdf/main/screenshots/edited.png)

A `PdfEditor` makes a new file from pages of others. The files themselves stay as
they are.

```dart
import 'package:femtoniq_pdf/editor.dart';

final editor = PdfEditor()
  ..add(invoice) // A PdfFile, from openPdf.
  ..add(terms, pages: [0, 2])
  ..move(2, 0)
  ..rotate(1) // To the right. A second number says how many quarters.
  ..stamp(
    PdfStamp(
      PdfText('مدفوع', style: red),
      style: normal,
      angle: 20,
      opacity: 0.8,
    ),
    pages: [0],
  )
  ..stamp(
    PdfStamp.each(
      (page) => PdfText('${page.number} / ${page.count}'),
      style: normal,
      place: PdfStampPlace.bottom,
    ),
  );
final result = editor.write(bytes);
```

To split a file, write a new one for each part, with the `pages` it takes.

A stamp can be any element: a text, a picture, a box or a table. With
`isBehind: true` it is below what the page draws, for a pale word such as "draft".
One that is too large for the page is drawn smaller, as a whole.

**What is not kept** is in `result.losses`. Look at it, and tell the person:

- `signature`: any change ends a digital signature. The new file proves nothing.
- `formFields`: what is filled in stays on the page, but cannot be changed there.
- `fieldValues`: a field was filled in, but the file does not say how to draw it. It is
  not on the new page.
- `links`: a link or a bookmark led to a page that is not taken.
- `attachments`, `scripts`, `structure`, `archiving`, `pageLabels` and `details`.

`result.repairs` says what was mended in damaged files, as when reading them.

**Locked files** throw a `PdfEditException`, as the new file has no lock. Agree to
that with `PdfEditor(allowsUnlocking: true)`.
[`example/edit.dart`](https://github.com/abulorianz/femtoniq_pdf/blob/main/example/edit.dart)
shows all of it.

## What it does not do yet

- Languages: the five above are tested. Others in the Arabic or Latin script, such as
  Persian or French, are not. A letter that the font lacks is an error, and is never
  drawn wrong.
- Scripts other than Arabic and Latin give a `PdfTextException`, and so do emoji, and
  a mark on a letter that Unicode has no single letter for, such as `x` with a cedilla.
- A copied line of two directions comes out in the order the reader chooses.
  Each word and number is found, but Chrome finds `INV-1024` inside an Arabic
  line only by its parts.
- Poppler's `pdftotext -layout` takes a word at a slant, such as a stamp with an
  `angle` of 20, apart into letters. It does the same with files of Chrome. Chrome and
  Microsoft Edge find the word.
- Firefox copies a vowel sign at the end of a word to the wrong side of the
  space after it. Text without vowel signs comes out right.
- Fonts: static TrueType. No variable fonts and no CFF outlines.
- Reading: no fax (CCITT, JBIG2) or JPEG 2000 pictures, and no old codes for
  Chinese, Japanese and Korean without a table in the file. A turned or curved
  text is read line by line, each with its angle.
- Tables: text over several lines in a table without lines is told apart from a new
  row by its distance, and a row with little in it is marked `mayBelongAbove`. A table
  that is only a picture is not read. When a table without lines goes on over pages, a
  row that stands alone on one of them is only in the text of the page.
- Changing: forms cannot be filled in or kept as forms, and a new file has no lock.
- `125 IQD` and `IQD 125` look the same inside an Arabic line. They are told apart
  by what was drawn first. Some programs, such as Chrome, draw from left to right,
  and then the currency comes first. The words themselves are always right.
