# Page tools header: keep the page count visible

Implements plan: `plans/20261206_114426_page_tools_header_page_count.md`

## What was wrong

The line under "Page tools" showed `<file name> · <N> pages` as one text with an ellipsis
at the end. A long file name pushed the page count off the line.

## What changed

- `lib/features/page_ops/presentation/page_ops_sheet.dart`
  - The line is now a `Row` with two texts. The file name sits in a `Flexible` and gets
    the ellipsis. The ` · <N> pages` text keeps its full width, so it is always shown.
  - `Flexible` (not `Expanded`) keeps the count right after a short name.
  - The shared subtitle style is now one local value (`subtitleStyle`).
- `test/features/page_ops/presentation/page_ops_sheet_test.dart`
  - The test host takes a `displayName`.
  - The existing check now looks for the name and the count as two texts.
  - New test: a very long name on a 360 px wide screen. The name is cut with an
    ellipsis, the count is shown in full and stays inside the screen, and there is no
    overflow error.

No new strings, so no ARB changes.

## Checks

- `dart format` — done.
- `flutter analyze` — no issues.
- `flutter test` — all 736 tests pass.
