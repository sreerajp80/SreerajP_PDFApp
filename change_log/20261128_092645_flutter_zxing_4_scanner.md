# Change log: Move flutter_zxing to 4.0 (new BarcodeScanner)

Implements plan: `plans/20261128_091830_flutter_zxing_4_scanner.md`

## Summary

`flutter_zxing` moved from 3.1.1 to 4.0.0. The Device sync QR scanner now uses the new
`BarcodeScanner` and `ScannerController` instead of the deprecated `ReaderWidget`. We use our
own starting and error views, so the package's built-in texts (six languages, not Malayalam
or Sanskrit) are never shown, and no new ARB keys were needed.

## What changed

| File | Change |
|---|---|
| `pubspec.yaml` | `flutter_zxing: ^4.0.0` (was `^3.1.1`) |
| `pubspec.lock` | `flutter_zxing` 4.0.0; no other package changed |
| `lib/features/nearby_transfer/presentation/scan_code_screen.dart` | Rewritten for the 4.0 API (below) |
| `test/features/nearby_transfer/presentation/scan_code_screen_test.dart` | **New** — 2 widget tests |
| `docs/dependencies.md` | `flutter_zxing` row: 4.0.0, the build hook, and how its texts are kept out |

### Scanner screen

- The screen owns a `ScannerController` for QR codes only
  (`formats: {BarcodeFormat.qrCode}`). Inverted codes stay on, as before, through
  `ReaderOptions.camera().copyWith(tryInvert: true)`, because the camera preset turns them off.
- `BarcodeScanner` with no template: no gallery, camera-switch or flash buttons, and no
  package text.
- `placeholderBuilder` shows a plain spinner. `errorBuilder` shows our existing localized
  camera-problem view ("Open settings" / "Try again").
- The screen listens to the controller's state. `running` marks the camera ready;
  `error` logs a warning (the exception type only; the scanned text is never logged) and
  shows the problem view. This replaces the old `onControllerCreated` callback.
- The 30-second camera start limit stays as a safety net.
- "Try again" stops and restarts the same controller. Before, it rebuilt the widget with a
  new key.
- `onDetect` takes the first barcode's text and runs the same `ScannedCode.parse(...)`
  logic as before.

### Test

The test host has no camera, and the camera never reports an error there; it just never
starts. The new tests check that after the 30-second limit the screen shows our own
localized problem view, with both buttons, in English and Malayalam. They do not test a
real scan; only a phone can do that.

## Checks

- `dart format` — clean.
- `flutter analyze` — no issues.
- `flutter test` — all 693 tests passed.
- **Not yet checked on a phone or built.** Run `flutter clean` once before the first build
  (the package asks for it). Then scan a real Device sync QR code, deny the camera
  permission once to see the problem view, and tap "Try again".

## Unchanged

- Android manifest: the removals of `RECORD_AUDIO`, `WRITE_EXTERNAL_STORAGE` and
  `READ_EXTERNAL_STORAGE` are still needed (the package still uses `camera` and
  `image_picker`) and stay as they are.
- No ARB changes.

## Security impact

A dependency change on the camera/QR path used only by Device sync. No new permissions, no
network. The package's native code is compiled locally from source bundled in the package.
