# Change log: reader two-finger tap, Full screen button, Edit in the menu

Implements plan: `plans/20261212_201435_reader_toolbar_two_finger_autoscroll.md` (option A).

## What changed

1. **Two-finger tap in the normal reader starts auto-scroll.**
   - `PinchZoomWrapper` now always gets `onTwoFingerTap` (before: only in full screen).
   - New `lib/features/viewer/presentation/two_finger_tap_action.dart`: a pure function
     `twoFingerTapAction(...)` that returns `toggle` (full screen), `enterAndPlay` (normal
     reader), `explainSinglePage` (Single page view: shows the existing
     `errorAutoScrollSingleView` message) or `ignore` (search, annotate or read aloud open).
   - `_onGeneralTap`: in the normal reader, the double tap that pdfrx reports for the two
     fingers (within 600 ms) is skipped, so a two-finger tap no longer zooms. A one-finger
     double tap still zooms as before.
2. **Full screen button in the bottom bar**, right after Reset zoom (`Icons.fullscreen`,
   tooltip `actionFullScreen`). Disabled when full screen is not allowed. The "Full screen"
   item was removed from the ⋮ menu.
3. **Edit moved to the ⋮ menu; View mode moved to the app bar.**
   - App bar: Search, Read aloud, View mode (`Icons.visibility_outlined`), ⋮.
   - ⋮ menu: "Annotate" is the first item; its pencil icon is filled while annotate mode is
     on. The "View mode" item was removed from the menu.
   - No new strings: all labels already existed in `en`, `ml` and `sa`.

## Files

- `lib/features/viewer/presentation/viewer_screen.dart`
- `lib/features/viewer/presentation/two_finger_tap_action.dart` (new)
- `test/features/viewer/presentation/two_finger_tap_action_test.dart` (new, 4 tests)
- `docs/features.md`
- `CHANGELOG.md`

## Checks

- `dart format`: no changes needed. `flutter analyze`: no issues. `flutter test`: all 812 pass.
- Dev profile build installed on both test phones. Checked by hand on one phone: the app
  bar shows the View mode button, Annotate is first in the ⋮ menu, and the new bottom-bar
  Full screen button opens full screen with the auto-scroll strip.
- **Not checked by tool:** the real two-finger tap on a phone. `adb input tap` can only
  send one finger, so this is left for manual testing.
