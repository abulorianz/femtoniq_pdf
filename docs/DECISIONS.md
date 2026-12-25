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

## Inspiration, approved

Ideas only. No code and no test files are copied.

| From | License | Taken | Not taken |
| --- | --- | --- | --- |
| [`payv`](https://pub.dev/packages/payv) | Apache-2.0 | Comparing every shape with HarfBuzz in the tests; refusing a font whose license bits forbid embedding | Its API |
| [HarfBuzz](https://github.com/harfbuzz/harfbuzz) | Old MIT | Each glyph keeps the letters it came from; a shaper for each script; a limit on the steps a font may take | A full port |
