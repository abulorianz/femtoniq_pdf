# Handoff — 2026-12-25

For whoever goes on with this work from another account. Read
[`AGENTS.md`](../AGENTS.md) first, then [`ROADMAP.md`](../ROADMAP.md) and
[`DECISIONS.md`](DECISIONS.md). They win over this file, and the repository
wins over all of them: check what is said here before relying on it.

## Where it stands

**0.1.0 is on [pub.dev](https://pub.dev/packages/femtoniq_pdf)** since
2026-12-25, under the publisher `femtoniq.com`. The published files are those of
`main` at `feaf8d8ba732499ed0f39f09393bb598106ff9d6`, but for the lines of
`publish_to: none` in `pubspec.yaml`, which stay in the repository. All work is
pushed; there is none left on a machine.

A tag `v0.1.0` and a release on GitHub are the owner's to make, if he wants them.

## What to do next: 0.2.0, reports

What belongs to it is in the ROADMAP. No code is written yet. The owner was
asked the eight questions below on 2026-12-25 and **has not answered them**. Ask
him first, all in one message and written out in full. "Agreed" means the
recommended option of each. Then write the answers into `DECISIONS.md`, from
number 26 on.

| # | Question | A | B | C | Recommended |
| --- | --- | --- | --- | --- | --- |
| 1 | How does an app write a report? | One `PdfReport` with a title, company, table and totals. Medium cost, least code in the app | Parts that the app puts together, such as `PdfReportHeader` and `PdfTotals`. Less cost, more code in each app | A template for each kind, such as `PdfInvoice`. More cost, and each new kind needs a release | A, built of the parts of B, which stay open to apps |
| 2 | Who gives an amount its form? | The package: `1250000` becomes `1,250,000`. Medium cost, one form everywhere | The app gives `1,250,000`. Less cost, but totals are harder to check | Both. More cost, and easy to mix up | A, with the decimals of each currency: 0 for IQD, 2 for USD |
| 3 | How are totals of several currencies shown? | A line for each currency below the table. Small cost | A column for each. Medium cost, takes width | A table for each. Medium cost, breaks the order of the dates | A |
| 4 | How do groups come, such as the sales of each customer? | The app gives group by group: a name, rows, a subtotal. Medium cost, memory stays flat | Sorted rows; a new name starts a group. Medium cost, a wrong order repeats groups | The package sorts. More cost, holds all rows in memory | A |
| 5 | What if a total of the app is wrong (decision 6)? | A typed error with both numbers. Small cost, no wrong report | Go on and tell the app. Medium cost, easy to overlook | A mark on the paper. Medium cost, the customer sees it | A. In a long file pages are already written by then, so the app deletes the file |
| 6 | Are there totals of each page? | Off, with an option. Medium cost, short invoices stay clean | Always on. Less cost, too much on one page | Carried forward: "so far" at the end of a page, and again on the next. More cost, good for statements | A, with both forms: the sum of the page, or carried forward |
| 7 | Where do fixed words come from, such as "page" and "total"? | Arabic and English are built in, the app gives others. Small cost | Five languages are built in. More cost, and Kurdish and Turkish need a reader who knows them | The app gives all. Less cost, more work for each app | A, and each word can be changed |
| 8 | The example that writes the same data to Excel? | A folder of its own with `femtoniq_xlsx` in its own `pubspec.yaml`. Small cost, nothing is added to the package | Only a text in the README. Less cost, CI does not check it | Later. No cost | A |

Then three pull requests: the report and its amounts; groups and totals; the
four examples and the one for Excel. **Show the owner pictures of how a report
looks, and wait for his yes, before merging.**

### Speed, if it is asked for again

10,000 rows take 1.1 s. The numbers are in the ROADMAP, and `tool/measure.dart`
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

## Not verified

- Adobe Reader. The owner has none and has dropped this check (2026-12-25), so do
  not ask him for it.
- A phone, for speed and memory.
- `sample.pdf` and `invoice.pdf` in Firefox itself; only its engine, pdf.js, was
  used, and it was not run on pictures or colours.

The limits that are known are in the ROADMAP, under stage 1.
