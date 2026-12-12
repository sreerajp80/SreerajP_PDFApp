# Full-screen reading with auto-scroll

**Status:** completed

## The issue

Readers want to read long PDFs hands-free: the page should move up slowly by itself,
at a speed they choose.

Today the reader has **no full-screen mode** at all (the app bar and bottom bar are always
shown), and there is no auto-scroll. The only "auto-scroll" today is the Read-aloud setting
that turns the page with speech; it is not related to this.

So this plan adds two things:

1. A **full-screen mode** in the reader.
2. **Auto-scroll** inside full screen, with play/pause and a speed.

## What the user will see

### Enter and leave full screen

- New item in the reader's ⋮ menu: **Full screen**.
- In full screen the app bar, bottom bar and the Android status and navigation bars are
  hidden (Android "immersive sticky" mode: a swipe from the edge shows the system bars for a
  moment).
- Leave full screen with the **Back** button, or the **Exit full screen** button on the
  control strip (below). Leaving also stops auto-scroll.
- Full screen is not saved: each time a file opens, it opens in the normal view.

### Control strip (in full screen only)

- A small floating strip at the bottom: **Play/Pause**, **Slower (−)**, the speed number
  (1–10), **Faster (+)**, **Exit full screen**. All icon buttons have localized tooltips.
- A **single tap** on the page shows or hides the strip. It hides itself 3 seconds after
  the last touch while playing, so it does not cover the text.

### Gestures (in full screen only)

| Gesture | Action |
|---|---|
| Two-finger tap (both fingers touch and lift quickly, without moving) | Play / pause |
| One-finger double tap on the **top half** | Faster (+1) |
| One-finger double tap on the **bottom half** | Slower (−1) |
| One-finger drag | Moves the page by hand. Scrolling pauses while the finger is down and goes on after it lifts |
| Pinch | Zoom, as now. A pinch is never taken as a two-finger tap |

- Each speed change shows a short label in the middle of the screen ("Speed 6") for about
  1 second, so the user gets feedback without the strip.
- In full screen the one-finger double tap no longer zooms (pdfrx's double-tap zoom is
  turned off there). Pinch zoom still works.

### Speed

- 10 levels. Level 1 is about 15 screen pixels per second, level 10 about 200, growing
  evenly in between. Default level 4.
- The speed is in **screen pixels**, so it feels the same at any zoom.
- The chosen level is saved and used next time (all files).

### Edge cases

- **End of the document:** scrolling stops, the button returns to Play, the strip shows.
- **Screen timeout:** while auto-scroll is playing, the screen is kept on. When paused or
  when full screen ends, the normal screen timeout comes back.
- **Single-page view (pages side by side, scrolls left-right):** smooth sideways scrolling
  is hard to read, so here Play shows a short message: "Auto-scroll works in Continuous or
  Book view". Not a dead button — it says why. (See the open question below.)
- **Search, Annotate, Read aloud:** Full screen is not offered while one of these is open,
  and opening one is not possible from full screen. Keeps the gestures from clashing.
- The app goes to the background → auto-scroll pauses.
- Leaving the reader always gives back the normal system bars and screen timeout.

## Files to change

| File | Change |
|---|---|
| `lib/features/viewer/presentation/viewer_screen.dart` | Full-screen state; hide app bar / bottom bar; menu item; Back leaves full screen first; pdfrx `onGeneralTap` for single and double tap in full screen; host the control strip |
| `lib/features/viewer/presentation/viewer_back.dart` | New back step "leave full screen" |
| `lib/features/viewer/presentation/widgets/pinch_zoom_wrapper.dart` | Report a two-finger **tap** (short, not moved) through a new optional `onTwoFingerTap` callback; pinch is unchanged |
| **new** `lib/features/viewer/presentation/auto_scroll_controller.dart` | A `ChangeNotifier` with a `Ticker`. Each frame moves the pdfrx matrix by `speed × frame time` along the vertical axis, stops at the end, pauses while a finger is down. No widgets, no `BuildContext` |
| **new** `lib/features/viewer/presentation/widgets/auto_scroll_strip.dart` | The floating control strip and the "Speed N" label |
| **new** `lib/features/viewer/domain/auto_scroll_speed.dart` | Level 1–10 → pixels per second (pure function, easy to test) |
| `lib/app/config/providers.dart` | `autoScrollSpeedProvider` (saved level) |
| `lib/core/constants/app_constants.dart` (where the pref keys live) | Pref key `reader.auto_scroll_speed` |
| **new** `lib/core/platform/screen_awake_channel.dart` | Keep screen on / off |
| `android/app/src/main/kotlin/in/sreerajp/pdfapp/MainActivity.kt` | Small method channel that sets/clears `FLAG_KEEP_SCREEN_ON` on the window. No new permission is needed for this flag |
| `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` | New strings (below), with `@` descriptions in `app_en.arb` |
| `docs/features.md`, `CHANGELOG.md` | Describe the feature |
| Tests (new) | `test/features/viewer/domain/auto_scroll_speed_test.dart`, `test/features/viewer/presentation/auto_scroll_controller_test.dart` (moves, stops at end, pauses on touch, clamps speed), `test/features/viewer/presentation/widgets/pinch_zoom_wrapper_test.dart` (two-finger tap vs pinch) |

New strings (short labels ≤ 20 / 22 chars): `actionFullScreen`, `actionExitFullScreen`,
`actionAutoScrollPlay`, `actionAutoScrollPause`, `actionAutoScrollFaster`,
`actionAutoScrollSlower`, `labelAutoScrollSpeed` ("Speed {level}"),
`errorAutoScrollSingleView` (long message). Malayalam and Sanskrit translations will be
written with the language pack glossary and flagged in the change log for native-reader
review.

No new package. Device sync of the speed setting is **not** in this plan (can be added later).

## How it works (short)

- pdfrx shows the page through a transform matrix (`PdfViewerController.value`).
  Auto-scroll moves that matrix a little every frame, using a `Ticker` (Flutter's
  once-per-frame clock), so the motion is smooth and matches the screen refresh rate.
- `PinchZoomWrapper` already watches raw finger events. It will also notice "two fingers
  down and up within 300 ms, moved less than 20 px" and call `onTwoFingerTap`. That never
  joins Flutter's gesture contest, so normal scrolling and pinch are not disturbed.
- pdfrx's `onGeneralTap` gives single tap and double tap with the tap position. In full
  screen the reader takes them: double tap y < half height → faster, else slower.

## Security impact

Touches a platform folder (`MainActivity.kt`) only to set the window flag that keeps the
screen on while playing. No new permission, no network, no storage change, no new
dependency. The flag is cleared on pause, on leaving full screen and on leaving the reader.

## Open question

In **Single-page view**, the plan shows a message instead of scrolling. Another choice
is to **turn the page** every few seconds there (speed = seconds per page). That is more
work and a second meaning for "speed". Recommendation: keep the message for now.

## Checks after the change

`dart format .`, `flutter analyze` (0 issues), `flutter test`, then a manual test on a dev
build: enter full screen, play, two-finger tap, double taps top/bottom, drag while playing,
pinch while playing, end of document, Back, rotate the phone, screen stays on.
