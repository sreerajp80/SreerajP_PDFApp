# Change log: Make the "Double-tap zoom" reader setting work

Implements plan: [plans/20261212_132853_double_tap_zoom_setting.md](../plans/20261212_132853_double_tap_zoom_setting.md)

## What changed

The Reader setting **Double-tap zoom** (Fit to Width / Zoom to 200%) was saved but never
used, so a double tap in the normal reader did nothing. Now:

- **Fit to Width:** a double tap fits the page width (`coverScale`).
- **Zoom to 200%:** a double tap zooms to 2.0 (the scale "Reset zoom" calls 100%),
  centred on the tapped spot.
- A second double tap, while still at that zoom (within 2%), goes back to the zoom before
  the first one. If nothing was saved, it goes to fit width (200% setting) or to 100%
  (Fit-to-Width setting).
- The zoom is animated with pdfrx `setZoom`.
- The setting is read at tap time, so a change in Settings works at once.
- In annotate mode a double tap does not zoom. In full screen, double tap still changes
  the auto-scroll speed.

## Files

New:

- `lib/features/viewer/domain/double_tap_zoom.dart` — `DoubleTapZoomMode` (maps the stored
  value, unknown values fall back to fit width) and `doubleTapZoomStep`, a pure function
  that picks the target zoom and what to keep for going back.
- `test/features/viewer/domain/double_tap_zoom_test.dart` — 9 tests.

Changed:

- `lib/features/viewer/presentation/viewer_screen.dart` — `_onGeneralTap` handles double
  tap outside full screen through the new `_doubleTapZoom`. The field
  `_zoomBeforeDoubleTap` keeps the zoom to go back to.
- `docs/features.md`, `CHANGELOG.md`.

No new strings, no new package, no native change.

## Security impact

None.

## Checks

- `dart format` — no changes needed.
- `flutter analyze` — no issues.
- `flutter test` — all 801 tests pass.
- Not done yet: a test on a real phone with both settings.

## Still open (not in this change)

Four more Reader settings are saved but not used by the reader: night colours on open
(`pdfInvertColorsProvider`), default page layout (`defaultPageLayoutProvider`), page
indicator (`showPageIndicatorProvider`) and remember last page
(`rememberReadingPositionProvider`). They need their own plan.
