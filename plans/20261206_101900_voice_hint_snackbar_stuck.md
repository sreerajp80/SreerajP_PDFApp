# Fix: Malayalam voice message stays forever and its Settings button does nothing

**Status:** completed

## The issue

When the user taps Listen on a Malayalam page and the Malayalam voice is off (or
not installed), the reader shows a message at the bottom of the screen:
"This page is in Malayalam. Turn on the Malayalam voice in Settings › Read aloud",
with a **Settings** button.

If the user ignores it, opens another PDF and comes back to Home:

1. **The message never goes away.** It is a `SnackBar` with a button (an
   "action"). In the Flutter version we use, a snackbar with an action has
   `persist` set to true by default, so it does not hide after a few seconds.
   It waits for the user to tap the button.
2. **The message follows the user to other screens.** The snackbar is shown on
   the app-wide `ScaffoldMessenger` (one message host for the whole app), not
   on the reader screen. Closing the reader does not remove it.
3. **The Settings button is dead.** The button runs
   `context.pushNamed(AppRoute.ttsSettings.name)`, using the reader screen's
   `context`. After the reader closes, that context is gone (unmounted), so the
   navigation call fails and nothing happens. This breaks the "never a dead
   button" rule.

Code: `lib/features/viewer/presentation/viewer_screen.dart`, method
`_explainVoiceProblem` (around line 1866).

## The fix

A message that belongs to a screen must not outlive that screen.

1. Add a small reusable helper, `ScreenSnackBars`, in `lib/core/widgets/`
   (a mixin for `State` classes). It:
   - keeps the screen's `ScaffoldMessenger` (saved in
     `didChangeDependencies`, so it is safe to use in `dispose`);
   - shows a snackbar for the screen and remembers it;
   - removes that snackbar in `dispose` if it is still open, so it cannot show
     up on Home or any other screen.
2. In the reader screen (`viewer_screen.dart`):
   - use the helper for the voice message;
   - set `persist: false` with a longer time (8 seconds), so the hint hides on
     its own. It is only a hint; the user sees it again the next time they tap
     Listen. (When TalkBack is on, Flutter still keeps it until it is tapped,
     which is correct for screen-reader users.)
   - in the button, check `mounted` and get the router before navigating, so
     the button always works while it is visible.
3. Showing a new voice message replaces an old one, instead of queueing many
   copies when the user taps Listen again and again.

### Not in this plan (follow-up to check)

Nine other screens and dialogs show "Try again" / "Undo" snackbars with an
action (page ops, printer, trust store, storage settings, signature details).
They also persist and, after their screen closes, their button does nothing
(they check `mounted` and quietly return). They can use the same helper later.
Some are shown just as a dialog closes, so each needs a careful look; that is
a separate change.

## Files to change

- `lib/core/widgets/screen_snack_bars.dart` — new helper mixin.
- `lib/features/viewer/presentation/viewer_screen.dart` — use the helper for
  the voice message; auto-hide; safe Settings button.
- `test/core/widgets/screen_snack_bars_test.dart` — new widget test: a
  snackbar shown by a screen is removed when that screen is popped; a new one
  replaces the old one.

No new strings, so no ARB changes. No dependency, permission or platform
changes.

**Security impact:** none (UI only).

## Testing

- `flutter analyze` and `flutter test`.
- Manual, dev build on Redmi 9A and Motorola: open a Malayalam PDF with the
  Malayalam voice off, tap Listen, ignore the message, open another PDF, go back
  to Home. The message must be gone. Also check that tapping Settings while the
  message is visible in the reader opens Read aloud settings, and that the
  message hides by itself after about 8 seconds.
