# Decisions of the owner

All of 2026-12-25.

| # | Question | Decision |
| --- | --- | --- |
| 1 | How is text shaped? | Our own engine for the Arabic and Latin scripts, taking ideas from `payv` and HarfBuzz |
| 2 | How does text stay searchable? | A code for each shape and its text (`ToUnicode`), and `ActualText` for the hard cases |
| 3 | Which order? | Writing, then reports, then reading. A small internal reader from the first day |
| 4 | How many packages? | One, with an entry point each for writing, reading and reports |
| 5 | Which license? | BSD 3-Clause |
| 6 | Who works out the totals? | The app gives them. The report works out page totals and checks the rest; the check can be turned off |
| 7 | What compresses? | The `archive` package |
| 8 | Which name? | `femtoniq_pdf` |

Stage 1:

| # | Question | Decision |
| --- | --- | --- |
| 9 | Where are the large official test files kept? | Not in the repository. CI downloads them each time and checks their SHA-256; a small sample is kept |
| 10 | Who sets the direction of a line? | Its first letter by default; the app can fix one direction for the file |
| 11 | How is stage 1 split? | Three pull requests: mixed lines and Latin; copying vowel signs; other fonts and bold |
| 12 | Who removes the line that tools add to pull request descriptions? | A workflow, as in `femtoniq_xlsx` |
| 13 | Are the parts of a number such as `INV-1024` written in another order, so that Chrome finds it whole inside an Arabic line? | Only if Firefox still finds it. It does not (it reads `-1024INV`), so the order stays |
| 14 | Which other fonts are tested? | Amiri and Scheherazade New, both under the SIL Open Font License |

0.1.0:

| # | Question | Decision |
| --- | --- | --- |
| 15 | How does an app write a file? | Elements in order, each put on the page as it comes, and elements that hold others, as rows and columns do in Flutter |
| 16 | How wide are the columns of a table? | The app says, in points or shares, or lets the first 100 rows say |
| 17 | What if a row does not fit on the rest of a page? | It moves to the next one as a whole. Only a row higher than a page is divided |
| 18 | What if a word or number is wider than its column? | A word breaks over two lines. A number is drawn smaller, down to 70%, and then it is an error |
| 19 | How is "page 3 of 50" written? | Room is left for the count, and it is filled in at the end of the file |
| 20 | How is 0.1.0 split? | Four pull requests: pages; tables; header, footer, colours and pictures; measuring |
| 21 | Which bold font is tested? | Vazirmatn Bold, in the tests only |
| 22 | What if a number after the first 100 rows is wider than its column? | The column widens from a new page on. An app that knows the longest text may name it instead, and the width is right from the start |
| 23 | Which look has a table when the app names none? | A line around each cell and every second row coloured, both together |
| 24 | Who merges a pull request? | The agent, once CI has passed. One with an open question, or with something to look at, waits for the owner |
| 25 | What is that look called, and which colours has it? | `PdfTableLook.ledger`: a blue header (`BDD7F0`) and light blue rows (`EAF3FB`). They are only the default: an app can change each colour and line |

0.2.0:

| # | Question | Decision |
| --- | --- | --- |
| 26 | How does an app write a report? | One `PdfReport`, built of parts such as `PdfReportHeader` that stay open to apps |
| 27 | Who gives an amount its form? | The package: `1250000` becomes `1,250,000`, with the decimals of its currency, 0 for IQD and 2 for USD |
| 28 | How are totals of several currencies shown? | A line for each currency below the table |
| 29 | How do groups come? | The app gives group by group: a name, rows, a subtotal |
| 30 | What if a total of the app is wrong (decision 6)? | A typed error with both numbers. In a long file pages are written by then, so the app deletes the file |
| 31 | Are there totals of each page? | Off, with an option of two forms: the sum of the page, or carried forward |
| 32 | Where do fixed words come from? | Arabic and English are built in, the app gives others, and each word can be changed |
| 33 | Where is the example that writes the same data to Excel? | In a folder of its own, with `femtoniq_xlsx` in its own `pubspec.yaml` |
| 34 | Does `publish_to: none` stay in the repository? | No. pub.dev cannot verify the repository with it. The owner still publishes |
| 35 | Which colours has a report when the app names none? | Green: `PdfTableLook.greenLedger`, with room between groups and totals. Each colour and each room can be changed. A table on its own stays blue (decision 25) |
| 36 | Is each version published as soon as it is done? | No. 0.2.0 is on `main` and waits, and is published together with what comes next |

0.3.0:

| # | Question | Decision |
| --- | --- | --- |
| 37 | What about a file that is a little damaged? | It is mended, and says so. The documentation says plainly that data may be lost or changed |
| 38 | And a locked file? | One that opens without asking is opened, and any other with its password |
| 39 | And a font that does not say its letters? | They are looked up by their standard names. The rest is U+FFFD, with how many there are and why |
| 40 | And a scanned page? | It is marked, and gives its picture. Later versions read the letters in it |
| 41 | How is text given? | By lines. The words and their places are worked out only when they are asked for |
| 42 | How are pictures given? | JPEG as it is, and all others as PNG |
| 43 | Which files of other programs are the tests? | Files with made-up texts, written here and kept in the repository |

0.4.0:

| # | Question | Decision |
| --- | --- | --- |
| 44 | Which files can be joined? | Locked ones with their password, and damaged ones, which are mended. The app is told |
| 45 | Is a new file made of a locked one locked? | No, and it is only made when the app agrees with `allowsUnlocking: true` |
| 46 | What stays of the original? | Pages, links and bookmarks. What cannot stay is reported, such as a signature. Later all of it, forms too |
| 47 | What can be drawn on a page? | Any element of the package, above or behind what is there, at any angle |
| 48 | How are tables found? | By the lines that are drawn, and by how the text is aligned where there are none |
| 49 | What about a cell that is not sure? | It is given, with how sure it is (certain, likely or weak) and why |
| 50 | And a table over several pages? | It is one when its columns are the same. Repeated headings are left out, and each row says its page |

0.5.0:

| # | Question | Decision |
| --- | --- | --- |
| 51 | When does 1.0.0 come? | After 0.5.0 has been tried in a real app on a phone |
| 52 | Which charts are there? | Bars, lines and circles, and the others: stacked, shares, areas, rings, points |
| 53 | Are the values written on a chart? | Where there is room, and the app can change it. The first colour is green |
| 54 | What else comes with them? | QR codes and barcodes, and links and bookmarks in the files we write. The password comes in a version of its own |
| 55 | What about names that could be better? | They are gone through once before 1.0.0 and shown to the owner. An old name works for one more version, with a warning. Three were changed: `turn` to `rotate`, `PdfDetails` to `PdfFileDetails`, and `PdfLine` to `PdfLineStyle` |
| 56 | And the files from Word and Excel for the tests? | The owner makes them with commands that are written for him, with made-up names |

After 0.5.0:

| # | Question | Decision |
| --- | --- | --- |
| 57 | Samsung Notes misses words in Arabic lines. Is text written in another way for it? | No. It does so with files of Word too, and no way of writing helped with words and numbers both. The README says it |
| 58 | Does 1.0.0 wait for a real app, as decision 51 says? | No. The numbers of the trial on the phone were good, so 1.0.0 comes first and the app after it (the owner, 2026-12-26) |
| 59 | What does a stable API hold? | What an app needs. The inside of fonts, pictures and reports was seen by mistake and is hidden. Enums may get new values in 1.x |

1.1.0, of 2026-12-27:

| # | Question | Decision |
| --- | --- | --- |
| 60 | What about letters that are written in another way in Unicode? | They are made the usual ones before they are drawn: marks join their letter (NFC), and the ready Arabic shapes become letters (NFKC, for their two blocks only). The order of vowel signs stays, and a tab is a space |
| 61 | How does an app know beforehand what a font cannot draw? | `font.missingIn(text)` gives a list of `PdfMissingCharacter`: each character with its place and the reason |

## Inspiration, approved

Ideas only. No code and no test files are copied.

| From | License | Taken | Not taken |
| --- | --- | --- | --- |
| [`payv`](https://pub.dev/packages/payv) | Apache-2.0 | Comparing every shape with HarfBuzz in the tests; refusing a font whose license bits forbid embedding | Its API |
| [HarfBuzz](https://github.com/harfbuzz/harfbuzz) | Old MIT | Each glyph keeps the letters it came from; a shaper for each script; a limit on the steps a font may take | A full port |
