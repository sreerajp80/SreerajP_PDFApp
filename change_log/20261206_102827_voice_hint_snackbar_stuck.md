# Change log: Malayalam voice message no longer gets stuck on Home

Implements plan: `plans/20261206_101900_voice_hint_snackbar_stuck.md`

## What was wrong

The reader's "This page is in Malayalam. Turn on the Malayalam voice…" message
is a snackbar with a **Settings** button. A snackbar with a button stays until it
is tapped, and it lived on the app-wide message host. So after the user ignored it
and opened another PDF, it stayed on Home. Its button used the closed reader's
`context`, so tapping it did nothing.

## What changed

- **New:** `lib/core/widgets/screen_snack_bars.dart` — `ScreenSnackBars` mixin
  for `State` classes.
  - `showScreenSnackBar(...)` shows a message straight away, replacing any
    message that is showing or waiting.
  - When the screen is disposed, its message is removed if it is still up.
    The removal runs right after that frame, because Flutter does not allow a
    rebuild while it is disposing widgets (the new test caught this).
  - Messages that are not the screen's own are left alone.
- **Changed:** `lib/features/viewer/presentation/viewer_screen.dart`
  - The reader state now uses `ScreenSnackBars`.
  - The voice message uses `showScreenSnackBar`, with `persist: false` and an
    8-second duration, so it hides by itself. With TalkBack on, Flutter still
    keeps it until it is tapped.
  - The Settings button checks `mounted` before it navigates.
- **New test:** `test/core/widgets/screen_snack_bars_test.dart`. It checks that:
  - a message with a button is removed when its screen closes;
  - a new message replaces the old one;
  - a message that is not the screen's own is left alone.

No new strings. No dependency, permission or platform changes.

## Checks

- `flutter analyze`: no issues.
- `dart format`: no changes needed.
- `flutter test`: all 726 tests pass.
- Manual test on Redmi 9A and Motorola (dev build): still to be done by the user.

## Follow-up (not done here)

Other "Try again" / "Undo" snackbars with buttons have the same weakness. They
are in page ops, printer, trust store, storage settings and signature details.
They can move to `ScreenSnackBars` in a separate change, one screen at a time.
