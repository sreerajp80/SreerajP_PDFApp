# Make the "Double-tap zoom" reader setting work

**Status:** completed

## The issue

Settings › Reader has a **Double-tap zoom** choice: "Fit to Width" or "Zoom to 200%".
It is saved (`doubleTapZoomProvider`, pref `settings.double_tap_zoom`), but **no code in the
reader reads it**. pdfrx 3.2.0 has no built-in double-tap zoom either, so a double tap in
the normal reader does nothing. A setting with no effect breaks the project rule "never a
dead button".

Found while adding full-screen auto-scroll
([plans/20261212_124756_fullscreen_auto_scroll.md](20261212_124756_fullscreen_auto_scroll.md)),
which already handles double tap in full screen (speed up / down).

## The fix

In the normal reader (not full screen), a one-finger double tap zooms as the setting says:

| Setting | First double tap | Second double tap (while still at that zoom) |
|---|---|---|
| Fit to Width | Zoom to fit the page width (`coverScale`) | Go back to the zoom before the first tap |
| Zoom to 200% | Zoom to 200% (`2.0`, the same scale "Reset zoom" calls 100%), centred on the tapped spot | Go back to the zoom before the first tap |

- "Still at that zoom" means within 2% of the target. Then the double tap goes back to the
  saved zoom. If there is no saved zoom (for example, the page was already at the target
  when tapped), it goes to fit width for the 200% setting, and to 100% for the
  Fit-to-Width setting.
- The zoom is animated (pdfrx `setZoom`, 200 ms), like the Page fit menu.
- Full screen keeps its own double tap (faster / slower). Not changed.
- While **annotate mode** is on, a double tap does not zoom, so a double tap with a pen tool
  does not jump the page. (Pinch still zooms.)
- The setting is read at tap time, so a change in Settings works without reopening the file.

## Files to change

| File | Change |
|---|---|
| `lib/features/viewer/presentation/viewer_screen.dart` | In `_onGeneralTap`, handle `doubleTap` when not in full screen: read `doubleTapZoomProvider`, zoom or go back. Keep the zoom before the tap in a field |
| **new** `lib/features/viewer/domain/double_tap_zoom.dart` | Pure function: given the setting, current zoom, fit-width zoom and saved zoom, return the target zoom and whether to save the current one. Easy to test |
| **new** `test/features/viewer/domain/double_tap_zoom_test.dart` | Fit width, 200%, the "second tap goes back" case, no saved zoom, unknown stored value falls back to fit width |
| `docs/features.md` | Describe the go-back behaviour |
| `CHANGELOG.md` | **Fixed** line |

No new strings, no new package, no native change.

## Security impact

None. No network, storage, permission, platform or dependency change.

## Not in this plan (found while checking)

Four more Reader settings are also saved but **not used by the reader**:

- `pdfInvertColorsProvider` (open files in night colours)
- `defaultPageLayoutProvider` (default view mode)
- `showPageIndicatorProvider` (show "page x of y")
- `rememberReadingPositionProvider` (remember the last page)

They are the same kind of dead setting. They need their own plan, because each one changes
how the reader opens a file.

## Checks after the change

`dart format .`, `flutter analyze` (0 issues), `flutter test`, then on a dev build: double
tap with each setting, double tap again to go back, change the setting while a file is
open, double tap in annotate mode, double tap in full screen still changes speed.
