# Change log: Full-screen reading with auto-scroll

Implements plan: [plans/20261212_124756_fullscreen_auto_scroll.md](../plans/20261212_124756_fullscreen_auto_scroll.md)

## What changed

The reader now has a **full-screen mode**, and inside it, **auto-scroll**: the pages move
up by themselves at a speed the reader chooses.

### Full screen

- New reader menu item **Full screen**. It shows only when search, annotate and read aloud
  are all closed, so their controls and gestures never clash.
- In full screen the app bar, the bottom bar, the notices and the Android system bars are
  hidden (immersive sticky mode).
- **Back** leaves full screen first (new back step `leaveFullScreen`, checked before search
  and annotate). The **Exit full screen** button on the strip does the same.
- Leaving full screen, or leaving the reader, pauses auto-scroll, gives back the normal
  system bars (edge-to-edge) and the normal screen timeout.

### Auto-scroll

- A floating strip at the bottom: Play/Pause, slower (−), "Speed N", faster (+), Exit.
  A single tap on the page shows or hides it; while playing it hides itself 3 seconds
  after the last touch. It shows again when scrolling stops at the end.
- Gestures in full screen:
  - two-finger tap: play / pause,
  - one-finger double tap on the top half: faster; bottom half: slower, with a short
    "Speed N" label in the middle of the screen,
  - a finger on the page holds the movement; it goes on after the finger lifts,
  - pinch zoom works as before and is never taken for a two-finger tap.
- 10 speed levels, from 15 to 200 screen pixels per second in even steps. Default 4.
  The level is saved (`settings.auto_scroll_speed`) and used for every file.
- The movement is done once per screen frame with a `Ticker`, by moving the pdfrx view
  matrix. When pdfrx can no longer move it (end of the document), auto-scroll stops.
- The screen is kept on only while auto-scroll is playing in full screen.
- In the **Single page** (side-to-side) view, Play shows a message that auto-scroll needs
  the Continuous or Two pages view, as the plan chose.
- Auto-scroll pauses when the app goes to the background.

## Files

New:

- `lib/features/viewer/domain/auto_scroll_speed.dart` — speed levels and pixels per second.
- `lib/features/viewer/presentation/auto_scroll_controller.dart` — the frame-by-frame mover
  (play, pause, faster, slower, hold while a finger is down, stop at the end).
- `lib/features/viewer/presentation/widgets/auto_scroll_strip.dart` — the control strip
  and the "Speed N" label.
- `lib/core/platform/screen_awake_channel.dart` — keep-screen-on bridge.
- Tests: `test/features/viewer/domain/auto_scroll_speed_test.dart`,
  `test/features/viewer/presentation/auto_scroll_controller_test.dart`,
  `test/features/viewer/presentation/widgets/pinch_zoom_wrapper_test.dart`.

Changed:

- `lib/features/viewer/presentation/viewer_screen.dart` — full-screen state, menu item,
  pdfrx `onGeneralTap` handling (single and double tap in full screen), the floating
  controls, keep-screen-on and lifecycle pause.
- `lib/features/viewer/presentation/viewer_back.dart` and its test — back leaves full
  screen first.
- `lib/features/viewer/presentation/widgets/pinch_zoom_wrapper.dart` — optional
  `onTwoFingerTap` (two fingers landing within 150 ms, lifting within 300 ms, each moving
  less than 20 px) and `onPointerCountChanged`. Pinch logic is unchanged.
- `lib/app/config/providers.dart` — `autoScrollSpeedProvider`.
- `lib/core/constants/app_constants.dart` — channel id `in.sreerajp.pdfapp/screen` and the
  pref key.
- `android/app/src/main/kotlin/in/sreerajp/pdfapp/MainActivity.kt` — a small method channel
  that sets or clears `FLAG_KEEP_SCREEN_ON` on the window.
- `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` (and the generated files) — 8 new
  strings.
- `docs/features.md`, `CHANGELOG.md`.

## Differences from the plan

- The pref key is `settings.auto_scroll_speed` instead of `reader.auto_scroll_speed`, to
  match every other saved setting.
- pdfrx turned out to have no built-in double-tap zoom, so nothing had to be turned off
  for the double-tap gestures.

## Security impact

Only a window flag (`FLAG_KEEP_SCREEN_ON`) is added on the native side. No new permission,
no network, no storage change, no new dependency. The flag is cleared on pause, on leaving
full screen and on leaving the reader.

## Checks

- `dart format` — no changes needed.
- `flutter analyze` — no issues.
- `flutter test` — all 792 tests pass (includes label length and translation parity).
- Not done yet: an Android build and a test on a real phone (gestures, keep-screen-on,
  rotation in full screen).

## Translations to review (native reader)

| Key | Malayalam | Sanskrit |
|---|---|---|
| `actionFullScreen` | പൂർണ്ണ സ്ക്രീൻ | पूर्णपटदर्शनम् |
| `actionExitFullScreen` | പൂർണ്ണ സ്ക്രീൻ വിടുക | पूर्णपटात् निर्गम्यताम् |
| `tooltipAutoScrollPlay` | സ്വയം സ്ക്രോൾ തുടങ്ങുക | स्वयंसरणम् आरभ्यताम् |
| `tooltipAutoScrollPause` | സ്വയം സ്ക്രോൾ നിർത്തുക | स्वयंसरणं विरम्यताम् |
| `tooltipAutoScrollFaster` | വേഗം കൂട്ടുക | वेगः वर्ध्यताम् |
| `tooltipAutoScrollSlower` | വേഗം കുറയ്ക്കുക | वेगः ह्रस्यताम् |
| `labelAutoScrollSpeed` | വേഗം {level} | वेगः {level} |
| `errorAutoScrollSingleView` | (long message) | (long message) |

"Scroll" is kept as the loanword സ്ക്രോൾ in Malayalam, as phone users say it.
"स्वयंसरणम्" (self-moving) for auto-scroll and "पट" for screen follow the existing
"पटं भ्रामयतु" (rotate screen). Please check both.
