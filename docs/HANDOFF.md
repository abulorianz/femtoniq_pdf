# Handoff — 2026-12-25

For whoever goes on with this work from another account. Read
[`AGENTS.md`](../AGENTS.md) first, then [`ROADMAP.md`](../ROADMAP.md) and
[`DECISIONS.md`](DECISIONS.md). They win over this file, and the repository
wins over all of them: check what is said here before relying on it.

## Where it stands

| Part of 0.1.0 | State |
| --- | --- |
| 1. Pages (#5) | On `main` |
| 2. Tables (#6) | On `main`, `b3179e07ba2ce0458d155971b9db4a684aa8a709` |
| 3. Looks (#7) | **Open.** Branch `feat/looks`, `14f24174975637d48caaa11097a56daac49f2cf4`, CI green. Not to be merged before step 1 below |
| 4. Numbers | Not started |

Nothing is on pub.dev. All work is pushed; there is none left on a machine.

## What to do next, in this order

### 1. The default look of a table, on `feat/looks`

Decision 23. The owner was shown three pictures: (A) thin lines below the rows,
(B) a line around each cell with a grey header, (C) every second row coloured,
and answered "B + C". It is read here as **one default with both: the lines of
`PdfTableLook.grid` and the coloured rows of `PdfTableLook.striped`**.

- Merge `main` into the branch first: this file and decisions 23 and 24 came
  after it. The two merge without a conflict.
- Add that look to `lib/src/layout/pdf_table_look.dart` as a constant with a
  name of its own. Keep `grid`, `striped`, `lined` and `plain` as they are.
- Make it the default in both constructors of `PdfTable`
  (`lib/src/layout/pdf_table.dart`), in place of `PdfTableLook.lined`.
- Test the default, and update the README, the CHANGELOG, `screenshots/proof.png`
  and the description of #7, which still calls this open. The number of bytes
  and the checksum in `test/document/pdf_document_writer_test.dart` change only
  if a table is added to that test.
- **Show the owner a picture of it and wait for his yes**, as decision 24 asks
  for anything that is seen. Then merge #7.

### 2. Numbers: the fourth pull request

Measure 10,000 rows, make it faster, and write the numbers into the ROADMAP.
Measured on 2026-12-25 on a cloud server with two cores, compiled with
`dart compile exe`, on `feat/looks`:

| Rows | Time | Memory of the process | File |
| --- | --- | --- | --- |
| 100 | 39 ms | 16 MB | 10,467 bytes |
| 1,000 | 321 ms | 17 MB | 58,283 bytes |
| 10,000 | 4,112 ms | 21 MB | 536,993 bytes |

The table had four columns: a serial number, an Arabic name with a Latin word,
an amount and a date. The first, third and fourth were `PdfWidth.fit()`, the
second a share, with a header and right to left. The program is not in the
repository; the new one belongs there, as a file in `tool/`.

- Profile before changing anything. Where the time goes was **not** measured.
- Memory hardly grows with the rows. Keep it so: a test checks that a page goes
  out before the last row is made.
- The shapes must stay those of HarfBuzz, and the bytes the same on the Dart VM
  and on Node.
- No phone was measured: `NOT VERIFIED`.

### 3. The release of 0.1.0

Give the CHANGELOG and the version their final form, run
`dart pub publish --dry-run`, and stop there. **The owner publishes**, and he
removes `publish_to: none` himself.

### 4. 0.2.0, reports

Questions for the owner come first, all in one message, before any code.
Decision 6 already says who works out the totals.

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
- Some tools add such a line to the description of a pull request when it is
  made or edited. The workflow `pr-description-cleanup.yml` removes it; check
  that it did.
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

These ran before parts 2 and 3. The programs were scratch files and are not
kept. After a change to shaping or to breaking lines, do the like again.

## Not verified

- Adobe Reader, for anything at all.
- A phone, for speed and memory.
- `sample.pdf` and `invoice.pdf` in Firefox itself; only its engine, pdf.js, was
  used, and it was not run on pictures or colours.

The limits that are known are in the ROADMAP, under stage 1.
