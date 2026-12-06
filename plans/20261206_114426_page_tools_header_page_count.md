# Page tools header: keep the page count visible

**Status:** completed

## Issue

In the Page tools bottom sheet, the line under the title shows the file name and the page
count as one text: `book.pdf · 21 pages`. It is one line with an ellipsis at the end.
When the file name is long, the ellipsis cuts the end of the whole line, so the
"· 21 pages" part is lost and the user cannot see the page count.

## Files to change

- `lib/features/page_ops/presentation/page_ops_sheet.dart`
- `test/features/page_ops/presentation/page_ops_sheet_test.dart`

## Fix

1. Split the one text into two texts inside a `Row`:
   - the file name, wrapped in `Flexible`, with `maxLines: 1` and
     `TextOverflow.ellipsis`, so only the name shrinks;
   - the page count, `' · ${l10n.descPageCount(pageCount)}'`, which keeps its full width.
   `Flexible` (not `Expanded`) keeps the count right next to a short name instead of
   pushing it to the far edge. A `Row` follows the reading direction, so this also works
   for right-to-left text without extra code.
2. Tests:
   - Change the old check `find.text('book.pdf · 19 pages')` to check the name and the
     count as two texts.
   - Let the test host take a `displayName`, and add a test with a very long file name on
     a narrow screen. It checks that the page count text is still fully shown (not
     clipped and inside the screen) and that no overflow error is thrown.
3. Run `dart format`, `flutter analyze` and `flutter test`.
4. Write a change log.

No new strings, so no ARB changes.

## Security impact

None. Layout change only.
