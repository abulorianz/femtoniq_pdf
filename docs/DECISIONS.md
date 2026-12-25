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

## Inspiration, approved

Ideas only. No code and no test files are copied.

| From | License | Taken | Not taken |
| --- | --- | --- | --- |
| [`payv`](https://pub.dev/packages/payv) | Apache-2.0 | Comparing every shape with HarfBuzz in the tests; refusing a font whose license bits forbid embedding | Its API |
| [HarfBuzz](https://github.com/harfbuzz/harfbuzz) | Old MIT | Each glyph keeps the letters it came from; a shaper for each script; a limit on the steps a font may take | A full port |
