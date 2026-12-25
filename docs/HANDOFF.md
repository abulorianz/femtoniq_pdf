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
| 3. Looks (#7) | On `main` |
| 4. Numbers (#9) | On `main` |

Nothing is on pub.dev. All work is pushed; there is none left on a machine.

## What to do next, in this order

### 1. The default look of a table

Done in #7 (decisions 23 and 25).

### 2. Numbers: the fourth pull request

Done: 10,000 rows in 1.1 s instead of 2.6 s, with the same bytes. The numbers
are in the ROADMAP, and `tool/measure.dart` takes them again. No phone and no
browser was measured: `NOT VERIFIED`.

What is left is spread out: about a sixth of the time is the compression in
`archive`, and no single function of ours stands out.

### 3. The release of 0.1.0

The version, the CHANGELOG and the README are final, and
`dart pub publish --dry-run` finds nothing wrong. It was run on a copy without
`publish_to: none`. **The owner publishes**, and removes that line himself. A
tag and a release on GitHub come after that.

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

These ran before parts 2 to 4. For part 4, the shapes, files and errors of
random lines were compared with those of the code before it, in all five test
fonts. All were the same, but for fonts broken on purpose: of 7,200 lines in
them, 34 no longer give an error, for a rule that they do not use, and 33 give
the same error with another detail. The programs were scratch files and are not
kept. After a change to shaping or to breaking lines, do the like again.

## Not verified

- Adobe Reader, for anything at all.
- A phone, for speed and memory.
- `sample.pdf` and `invoice.pdf` in Firefox itself; only its engine, pdf.js, was
  used, and it was not run on pictures or colours.

The limits that are known are in the ROADMAP, under stage 1.
