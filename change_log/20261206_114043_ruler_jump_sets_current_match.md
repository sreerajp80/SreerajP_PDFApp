# Ruler jump sets the current match

Implements plan: [plans/20261206_113632_ruler_jump_sets_current_match.md](../plans/20261206_113632_ruler_jump_sets_current_match.md)

## The problem

In Find, a tap on the match ruler moved the view to a page with a match, but the match
counter did not follow. It still said "1 of 103", so the down arrow went to match 2, back
near the start of the file.

## What changed

- `lib/features/reading/presentation/pdf_search_controller.dart` — new
  `selectFirstMatchOnPage(int page)`. It makes the first match on that page the current one
  and tells listeners. It returns `false` when the page has no match, and does nothing (and
  tells no one) when that match is already current.
- `lib/features/viewer/presentation/viewer_screen.dart` — the ruler now calls a new
  `_selectRulerPage(page)` instead of `goToPage`.
  - It selects the match through the controller. The existing `_onSearchChanged` listener
    then moves the view with `_goToHit`, which keeps the reader's zoom and centres the match.
  - If the match was already current (the reader scrolled away by hand), no listener fires,
    so the screen calls `_goToHit` itself.
  - If the page has no match (the ruler should never offer one), it falls back to
    `goToPage`, so the tap is never dead.
- `test/features/reading/presentation/pdf_search_controller_test.dart` (new, 6 tests) — the
  controller had no tests before. Covers: selecting the first match on a page, `next()`
  carrying on from the selected match, a page with no match, and when listeners are told.

## Not changed

- No new user-visible text, so no ARB changes.
- No `CHANGELOG.md` entry: the ruler is still in the Unreleased section.

## Checks

- `dart format` on the changed files: no changes.
- `flutter analyze`: no issues.
- `flutter test`: all 735 tests pass.
- Manual check on a phone is still to do: search a word with many matches, tap the ruler near
  the end, check the counter, then press down.
