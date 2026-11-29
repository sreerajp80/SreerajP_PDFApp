# Move flutter_zxing to 4.0 (new BarcodeScanner)

**Status:** completed

## What the issue is

`flutter_zxing` is held at 3.1.1 (see `plans/20261128_091116_upgrade_packages.md`). Version
4.0.0 has a new engine (zxing-cpp 3.2.0) and smaller native code (+2.7 MB per Android ABI
instead of 6.1 MB). It deprecates the 3.x API we use (`ReaderWidget`, `Code`, `Format`),
which is removed in 5.0, so we should move to the new `BarcodeScanner` now.

The only user is `lib/features/nearby_transfer/presentation/scan_code_screen.dart`, the
Device sync QR scanner.

## What I found in the 4.0 API

- `BarcodeScanner(controller:, onDetect:, errorBuilder:, placeholderBuilder:)`.
  With **no template**, the overlay only dims the camera and draws brackets — **no text**.
- The scanner's only texts are in its default "starting" placeholder and its default
  error view. Both can be replaced through `placeholderBuilder` and `errorBuilder`. If we
  give our own, **none of the package's six-language texts are shown**, so we need **no new
  ARB keys**. Our existing localized camera-problem view (`errorCameraUnavailable`,
  "Open settings", "Try again") is reused as-is.
- `ScannerController(formats: {BarcodeFormat.qrCode}, options: …)` — QR only.
  `ReaderOptions.camera()` sets `tryInvert: false`; we keep today's behavior with
  `.copyWith(tryInvert: true)`.
- `onDetect` gives a `BarcodeCapture` with `barcodes`; each `Barcode.text` is a non-null
  `String`.
- The controller is a listenable with `ScannerState.status` (`idle`, `starting`, `running`,
  `paused`, `error`) and `error` (`CameraPermissionException`, `CameraInUseException`, …).
  Camera errors are now reported directly, instead of the old
  `onControllerCreated(controller, error)` callback.
- No gallery, camera-switch or flash buttons appear without a template (same as today).
- 4.0 has no `android/` folder: it is an FFI plugin built by a Dart build hook that
  compiles the bundled zxing-cpp source with the NDK. Nothing is downloaded.
- It still depends on `camera` and `image_picker`, so the manifest removals of
  `RECORD_AUDIO`, `WRITE_EXTERNAL_STORAGE` and `READ_EXTERNAL_STORAGE` are still needed.
  They stay as they are.

## Files to change

- `pubspec.yaml` — `flutter_zxing: ^4.0.0`.
- `pubspec.lock` — from `flutter pub get`.
- `lib/features/nearby_transfer/presentation/scan_code_screen.dart`:
  - own a `ScannerController` (QR only, inverted codes on); create it in `initState`,
    dispose it in `dispose`;
  - `BarcodeScanner(controller:, onDetect:, errorBuilder:, placeholderBuilder:)`;
  - `onDetect`: take the first barcode's text, then the same `ScannedCode.parse(...)` logic
    as today (reject → snack bar; accept → go to the receive screen once);
  - listen to the controller: `running` → camera ready (cancel the 30-second timer);
    `error` → log a warning (no secrets, no code content) and show our camera-problem view;
  - keep the 30-second start limit as a safety net;
  - "Try again" → `controller.start()` and re-arm the timer;
  - `placeholderBuilder` → a plain progress spinner (no text);
  - `errorBuilder` → our existing `_CameraProblem` view.
- `test/features/nearby_transfer/presentation/scan_code_screen_test.dart` — **new**, if
  the scanner can be built in a widget test without a camera: check that the camera-problem
  view (localized text and both buttons) shows when the camera fails. If the camera plugin
  cannot be faked cleanly, I will skip this test and say so in the change log instead of
  adding a fragile one.
- `docs/dependencies.md` — `flutter_zxing` row: version 4.0.0, drop the "held at 3.x" note,
  note the build hook (no download) and that our own views replace all scanner texts.

## Plan for the fix

1. Edit `pubspec.yaml`, run `flutter pub get`.
2. Rewrite the scanner screen as above.
3. `dart format .`, `flutter analyze` (0 issues), `flutter test`.
4. Update `docs/dependencies.md`, write the change log, plan → `completed`.
5. You build and test on a phone: scan a real Device sync QR code; deny camera
   permission once to see the problem view; tap "Try again".

## Risks

- The first build after the upgrade needs `flutter clean` once (the package says so). The
  build hook also needs the NDK, which Flutter already uses for this project.
- 4.0.0 is a new major release. The phone test is the real check.
- `DetectionMode.distinct` (the default) reports each code once. If a wrong code is
  rejected, scanning it again does not show the snack bar a second time. That is fine —
  the message is already on screen.

## Security impact

Dependency change on the camera/QR path used only by Device sync. No new permissions; the
existing manifest removals stay. No network. The scanned code text is never logged.
