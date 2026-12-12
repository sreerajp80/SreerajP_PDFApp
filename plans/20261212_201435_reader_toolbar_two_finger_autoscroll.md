# Reader: two-finger tap starts auto-scroll, Full screen button, Edit moves to menu

**Status:** completed

## The issues (from manual testing on the Redmi 9A phones)

1. **A two-finger tap in the normal reader zooms the page.** It should start auto-scroll.
   Cause: the two-finger tap is only listened for in full screen
   (`onTwoFingerTap: _fullScreen ? _onTwoFingerTap : null`). In the normal reader the two
   fingers reach pdfrx as two quick taps, so pdfrx reports a **double tap**, and the
   double-tap zoom runs.
2. **Full screen is hard to find.** It is only in the ⋮ menu. The user wants a button in
   the bottom bar, next to "Reset zoom".
3. **Too many app bar buttons.** Move **Edit (Annotate)** into the ⋮ menu, and put
   **View mode** in the app bar in its place. (View mode is in the ⋮ menu today.)

## The fix

### 1. Two-finger tap in the normal reader

- Always pass `onTwoFingerTap` to `PinchZoomWrapper` (not only in full screen).
  `onPointerCountChanged` stays full-screen only (it holds the auto-scroll).
- A new small pure function decides what a two-finger tap does, so it can be unit tested:
  `twoFingerTapAction({fullScreen, canEnterFullScreen, singlePageView})` returns one of:
  - `toggle` — in full screen: play / pause (same as today).
  - `enterAndPlay` — normal reader, full screen allowed, not Single page view:
    go to full screen **and** start auto-scroll at once.
  - `explainSinglePage` — Single page (side-to-side) view: show the existing message
    "auto-scroll needs Continuous or Two pages" (`errorAutoScrollSingleView`), stay as is.
  - `ignore` — search, annotate or read-aloud is open: do nothing.
- In `_onGeneralTap`, the normal-reader branch also skips the double tap that comes within
  600 ms of a two-finger tap (the full-screen branch already does this). So a two-finger
  tap **never zooms** any more. A one-finger double tap still zooms as before.

**Choice for you — where auto-scroll runs.** You said "make auto scroll work in this
screen". Two ways:

- **A (my recommendation):** two-finger tap goes to full screen and starts scrolling at once.
  All the auto-scroll parts (Play/Pause strip, speed double-tap, keep screen on, page pill,
  Back to leave) already live in full screen and are tested. Small, safe change.
- **B:** auto-scroll in the normal reader, with the app bar and bottom bar still showing.
  It needs a second set of controls and new rules there (for example, one-finger double tap
  would mean both "zoom" and "speed"). Bigger change, more places for bugs, and less text
  on a small screen.

I am fairly sure A is better for a 6.5-inch phone. The plan below is written for A.

### 2. Full screen button in the bottom bar

- `_buildBottomBar`: add an `IconButton` (`Icons.fullscreen`, tooltip `actionFullScreen`)
  right after "Reset zoom". Disabled (greyed) when full screen is not allowed (no document
  yet, search, annotate). With read-aloud on, the bottom bar is the TTS bar, so it does not show.
- Remove the "Full screen" item from the ⋮ menu, so it lives in one place.

### 3. Edit to the menu, View mode to the app bar

- App bar: replace the Edit `IconButton` with a View mode `IconButton`
  (`Icons.visibility_outlined`, tooltip `tooltipViewMode`, opens `_showViewModeDialog`).
- ⋮ menu: remove the "View mode" item; add an "Annotate" item (`actionAnnotate`) at the
  top of the menu. Its icon shows the state: `Icons.edit` when annotate mode is on,
  `Icons.edit_outlined` when off. Choosing it toggles annotate mode, as the button did.
  Back still leaves annotate mode (no change to `viewer_back.dart`).
- No new strings: `actionFullScreen`, `tooltipViewMode` and `actionAnnotate` already exist
  in all three languages.

## Files to change

- `lib/features/viewer/presentation/viewer_screen.dart` — the three changes above.
- `lib/features/viewer/presentation/two_finger_tap_action.dart` — **new**, the pure
  decision function and its enum.
- `test/features/viewer/presentation/two_finger_tap_action_test.dart` — **new**, one test
  per outcome.
- `docs/features.md` — update the "Full Screen & Auto-Scroll" and "Double-Tap Zoom" lines,
  and the toolbar description.
- `CHANGELOG.md` — one "Changed" line.
- `change_log/<timestamp>_reader_toolbar_two_finger_autoscroll.md` — new, after the work.

## Checks

- `flutter analyze` (0 issues), `flutter test` (all pass), `dart format`.
- Build the dev profile APK, install on both phones, and check: two-finger tap in the
  normal reader starts full-screen auto-scroll; one-finger double tap still zooms; the
  new bottom-bar button opens full screen; Edit is in ⋮ and View mode is in the app bar.

## Security impact

None. No change to network, storage, permissions or dependencies.
