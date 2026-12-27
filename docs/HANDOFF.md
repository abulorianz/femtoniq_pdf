# Handoff — 2026-12-27

For whoever goes on with this work from another account. Read
[`AGENTS.md`](../AGENTS.md) first, then [`ROADMAP.md`](../ROADMAP.md) and
[`DECISIONS.md`](DECISIONS.md). They win over this file, and the repository
wins over all of them: check what is said here before relying on it.

## Where it stands

**0.1.0 is on [pub.dev](https://pub.dev/packages/femtoniq_pdf)** since
2026-12-25, under the publisher `femtoniq.com`, with a tag `v0.1.0` at
`feaf8d8ba732499ed0f39f09393bb598106ff9d6` and a release on GitHub.

`publish_to: none` is gone (decision 34). **Still, only the owner publishes.**

## 0.2.0, reports

All of it is on `main`: decisions 26 to 35. The report is in `lib/reports.dart`
and `lib/src/report/`, the rows at the end of a page are placed by
`lib/src/document/table_pages.dart`, and the examples are in `example/reports`
and `example/excel`. The version, the CHANGELOG and the README are set.

It was not published on its own, and is part of 0.3.0 (decision 36).

## 0.3.0, reading

Decisions 37 to 43. The entry point is `lib/reader.dart`, and the code is in
`lib/src/read/` and `lib/src/crypto/`:

- `pdf_file_reader.dart` finds the objects, mends a damaged file with
  `object_search.dart`, and unlocks it with `unlocking.dart`.
- `page_content.dart` follows the commands of a page, `text_font.dart` says what
  each code is, and `text_lines.dart` puts the letters into lines.
- `pdf_file.dart` is what an app uses.

**0.3.0 is on [pub.dev](https://pub.dev/packages/femtoniq_pdf)** since 2026-12-26,
from `d7fe27fea6af4b339f98cc9d10911a7c84fed115`. The published files are those of
`main` but for their line ends, which Windows changed; `.gitattributes` stops that
from now on. All tests pass on the published files. **Only the owner publishes.**

The samples of Word and Excel are made by `tool/office_samples.ps1`, which runs on the
owner's computer.

## 0.4.0, changing files and reading tables

Decisions 44 to 50. **0.4.0 is on [pub.dev](https://pub.dev/packages/femtoniq_pdf)**
since 2026-12-26, from `dfd43f58ff8851c443db2e510b4954862180ff16`. The published files
are those of `main` but for the line ends of files that were on the owner's computer
before `.gitattributes`. All tests pass on them. **Only the owner publishes.**

0.4.1 mends the place of a stamp with large margins, and has the pictures and first
steps of the README. `tool/gallery/pictures.py` makes `overview.png` and `tables.png`.

Changing: `lib/editor.dart` and `lib/src/edit/`.

- `pdf_editor.dart` is what an app uses, and `edit_source.dart` is a file that pages
  are taken from.
- `object_copier.dart` copies objects as they are, with numbers in all their digits,
  and `page_writer.dart` writes a page with what is drawn on it.
- `page_notes.dart` keeps links and notes and draws fields into the page;
  `bookmarks.dart`, `destinations.dart` and `layers.dart` do what they are named after.

Tables: in `lib/src/read/`.

- `drawn_lines.dart` collects the lines of a page and `line_grid.dart` makes boxes of
  them; `lined_tables.dart` puts the text into the boxes.
- `aligned_tables.dart` finds tables without lines, and `table_rows.dart` tells a new
  row from a text that goes on.
- `table_joiner.dart` joins tables over pages.

0.4.1 is on pub.dev since 2026-12-26, from
`4c586b6fbd3db29aa27845a9f6ece7a61f33e326`, and all tests pass on it.

## 0.5.0, charts, codes and links

Decisions 51 to 56. **0.5.0 is on [pub.dev](https://pub.dev/packages/femtoniq_pdf)**
since 2026-12-26, from `021bad5f0bd261434574c044d6406eac1315ea08`, with a tag and a
release. The published files are those of `main` but for line ends, and all 1,249 tests
pass on them.

- `lib/src/layout/pdf_drawing.dart` is what charts and codes are made of: an element
  that draws itself with shapes. It is not a part of the API.
- `lib/src/layout/laid_mark.dart` and `lib/src/document/page_marks.dart` are for links
  and bookmarks.
- `lib/src/code/` has the codes, and `lib/src/chart/` the charts: `chart_sheet.dart` has
  what all share, and `chart_plot.dart` the axes.
- The colours were chosen with a program that checks how far neighbours are apart for
  people who do not see all colours, and against white. Check a change to them again.

## 1.1.0, what came up in Mowalled

Decisions 60 and 61.

- `lib/src/shaping/unified_text.dart` makes the usual letters of a text, with
  `composition.dart` and `drawn_forms.dart` in `lib/src/unicode/`. `LineShaper.prepare`
  calls it, and keeps where each letter was typed for the errors.
- `lib/src/layout/missing_characters.dart` lays a text out as the writer does, and
  collects the faults in place of throwing the first one.

## What to do next

1. Merge and publish 1.1.0, if it is not on pub.dev yet.
2. One of the owner's own apps, Mowalled: the receipt of a subscription with a QR code,
   in its repository and by its rules (decision 58). The small app that was measured on
   a phone is not in this repository.

From 1.0.0 on, nothing that an app can see is taken away or renamed before 2.0.0. What
the package needs of its own public classes is in extensions beside them, such as
`FontInside`, which the entry points do not export.

**Show him pictures of whatever has a look, and wait for his yes, before
merging.**

### Speed, if it is asked for again

10,000 rows take 1.1 s, and a report of 10,000 rows 2 s on a phone. The numbers are in the ROADMAP, and `tool/measure.dart`
takes them again. What is left is spread out: about a sixth of the time is the
compression in `archive`, and no single function of ours stands out.

## How the owner decides

- For each decision, at least three options, each with its cost and an example,
  then the one you recommend and why. All open questions go into one message,
  written out in full: he does not keep the numbers of old ones in mind.
- Any download is approved first: link, size, license and place.
- Say when a pull request is open, when its checks fail or pass, and when it is
  merged, with the full commit SHA. Say what is done, what is left, and what is
  not verified. Never say that a test passed without its output.

## Traps

- **No line that names a tool or an assistant** in a commit, a pull request or a
  merge: no `Co-authored-by`, no "Generated with". Look before merging, not
  after. Commit as the owner:
  `abu_lorianz <50519242+abulorianz@users.noreply.github.com>`.
- Some tools add such a line to the description of a pull request when they make
  or edit it. The workflow `pr-description-cleanup.yml` removes it, but **it
  stays in the history of the description**, where everyone can read it. So push
  the branch and give the owner a link that fills in the title and the text:
  `https://github.com/abulorianz/femtoniq_pdf/compare/main...BRANCH?quick_pull=1&title=...&body=...`.
  He opens the pull request, and nothing is added. Do not edit the description
  after that.
- If the line is there after all, stop and tell the owner before merging. He
  deletes that version under "edited", above the description.
- When squashing, give the title and the message yourself, so that nothing is
  added to them.
- Merged branches delete themselves. `main` takes no direct or forced push.
- Work on the stable Dart SDK; CI also runs 3.8.0. The other programs and their
  versions are in `.github/workflows/ci.yml`.
- `dart pub downgrade archive`, the last of the checks, changes the local
  packages. Run `dart pub upgrade` after it.
- The internal reader cuts a line where a gap is wider than the letters are
  high. Cells with little padding read as one line in tests.
- Generated files are never edited by hand: `test/shaping/harfbuzz_expected.dart`,
  the Dart files in `test/fonts/`, `test/image/image_samples.dart`, and
  `bidi_data.dart` and `joining_data.dart` in `lib/src/unicode/`. The first
  lines of each name the program that writes it.

## Checked outside CI, and not repeated there

- Random lines compared with HarfBuzz: 60,000 in Amiri and Scheherazade New.
- 17,991 random texts at random widths in three fonts, read back unchanged.
- 4,000 broken copies of each test font: a typed error or a file, never a hang.

These ran before parts 2 to 4. For part 4, the shapes, files and errors of
random lines were compared with those of the code before it, in all five test
fonts. All were the same, but for fonts broken on purpose: of 7,200 lines in
them, 34 no longer give an error, for a rule that they do not use, and 33 give
the same error with another detail. The programs were scratch files and are not
kept. After a change to shaping or to breaking lines, do the like again.

The owner scanned a QR code with the camera of his phone (2026-12-26). He searched for a
stamp at an angle of 20 in Microsoft Edge: it finds the word, and marks each letter with a
narrow bar of its own (2026-12-27).

## Not verified

- Adobe Reader. The owner has none and has dropped this check (2026-12-25), so do
  not ask him for it.
- The memory that is used on a phone. Its speed is in the ROADMAP.
- `sample.pdf` and `invoice.pdf` in Firefox itself; only its engine, pdf.js, was
  used, and it was not run on pictures or colours.

The limits that are known are in the ROADMAP, under stage 1.
