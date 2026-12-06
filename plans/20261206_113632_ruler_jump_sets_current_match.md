# Ruler jump sets the current match

**Status:** completed

## The issue

In Find, the match ruler (the bar under the page) jumps to a page with a match. But the
match counter in the search bar does not follow. After a jump to, say, page 60, it still
says "1 of 103". The down arrow then goes to match 2, back near the start of the file.

Cause: the ruler only moves the view (`_controller.goToPage(...)` in `viewer_screen.dart`).
The search controller keeps its own "current match" number (`currentIndex`), and only
`next()`, `previous()` and the first hit change it. So the view and the counter disagree.

The page indicator ("Page x of y") is not the problem: it already updates through
`_onPageChanged`. The number that is wrong is the **match** counter.

## Files to change

- `lib/features/reading/presentation/pdf_search_controller.dart`
- `lib/features/viewer/presentation/viewer_screen.dart`
- `test/features/reading/presentation/pdf_search_controller_test.dart` (new)

## The fix

1. **Search controller** — add `bool selectFirstMatchOnPage(int page)`.
   - Finds the first hit in `state.hits` with `pageNumber == page`.
   - If found and it is not already the current match, sets `currentIndex` to it and
     notifies listeners. Returns `true` when a matching hit exists, `false` when the page
     has no hit (nothing changes then).
   - There is no existing "update the counter" function to call: today the counter only
     moves by one step. So this new method is the counter-updating function.

2. **Viewer screen** — the ruler's `onPageSelected` calls the new method instead of
   `goToPage`.
   - When `currentIndex` changes, the existing `_onSearchChanged` listener already calls
     `_goToHit`. That brings the match itself into view and keeps the reader's zoom, which
     is better than `goToPage` (which resets the zoom and shows only the top of the page).
   - Edge case: if the chosen match is already the current one (for example the reader
     scrolled away from match 1 by hand, then tapped the ruler near it), the index does not
     change, so no listener fires. In that case the screen calls `_goToHit(current)`
     itself, so the tap still moves the view.
   - If the method returns `false` (should not happen, the ruler only offers pages with
     hits), fall back to `goToPage` so the tap is never dead.

3. **Tests** — new `pdf_search_controller_test.dart` with a small fake `PageTextSource`:
   - after a search, `selectFirstMatchOnPage` sets `currentIndex` to the first hit on that page;
   - `next()` after that goes to the hit right after it (not back to match 2);
   - a page with no hits returns `false` and leaves `currentIndex` unchanged;
   - selecting the current match again does not notify listeners.

## Not changed

- No new user-visible text, so no ARB changes.
- No `CHANGELOG.md` entry: the ruler itself is still in the Unreleased section, so this is a
  fix inside an unreleased feature, not a change users have seen.

## Checks after the change

- `dart format .`, `flutter analyze` (0 warnings), `flutter test`.
- Manual: search a word with many matches, tap the ruler near the end, check the counter
  shows the right number, then press down and check it goes to the next match after it.
