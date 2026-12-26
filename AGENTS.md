# femtoniq_pdf — Agent Entry Point

> Taken from the owner's start prompt and his eight decisions of 2026-12-25.
> A new permanent rule here needs the owner's explicit approval.

Read this file, then [`ROADMAP.md`](ROADMAP.md) and
[`docs/DECISIONS.md`](docs/DECISIONS.md), before any change. Work that was left
half-way is in [`docs/HANDOFF.md`](docs/HANDOFF.md).

## Boundary

- A general, public package. It holds no code, names, texts or rules from any
  app that uses it. An app's needs become general options, never special
  cases.
- Inspiration from another package is shown to the owner first (what is
  taken, what is not, and its license), and used only once he approves. No
  code is copied.
- Any download is approved first: link, size, license and place.

## What the package keeps

- Pure Dart: no Flutter import and no native code. It runs on phones,
  desktops, servers and the web (CI tests on Node, without `dart:io`).
- `archive` is the only runtime dependency. A new one needs the owner's
  approval.
- Real text: what is written can be searched, selected and copied in the
  order it was typed.
- Nothing is drawn wrong silently. A letter the font lacks, or a text that
  cannot be laid out right yet, gives a typed error.
- Reading never throws for a damaged or hostile file, and never hangs: it
  gives a failure with a fixed code, within limits. Scripts in a file are
  never run and links never opened.
- Amounts are exact decimal text, never a `double`.
- Digits 0-9 are the default in every language.
- The same input gives the same bytes on every platform.

## Layers

Each folder of `lib/src` has one job, and may use only those before it:

`errors` · `compression` · `crypto` · `objects` · `unicode` → `font` · `bidi` · `image` →
`shaping` → `write` · `read` · `layout` → `code` · `document` → `report` · `edit` →
`chart`

Files are small, one job each.

## Work

- `main` takes changes only through a branch, a pull request and a passing
  CI. The agent then merges, unless a question is open or there is something
  to look at: that waits for the owner (decision 24). Give the full commit SHA
  after any change.
- The owner publishes.
- Before a pull request, all of these. A check that did not run is reported
  as `NOT VERIFIED`.

```sh
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
dart test -p node
dart run example/example.dart
python3 tool/check_sample.py build/sample.pdf build/invoice.pdf
dart run example/reports.dart
python3 tool/check_report.py build
dart run example/edit.dart
python3 tool/check_edited.py build
dart run example/charts.dart
python3 tool/check_charts.py build
dart pub get --directory example/excel
dart analyze --fatal-infos example/excel
dart run example/excel/bin/main.dart
dart run tool/pictures.dart
python3 tool/image_samples.py --check build/pictures.pdf
python3 tool/harfbuzz_expected.py --check
python3 tool/font_to_dart.py --check
python3 tool/pdf_samples.py --check
python3 tool/unicode_tables.py --download build/ucd
python3 tool/unicode_tables.py --check build/ucd
dart run tool/bidi_conformance.dart build/ucd
dart pub downgrade archive && dart analyze --fatal-infos && dart test
```

- Every change of behaviour has tests, and the CHANGELOG and README say it.
