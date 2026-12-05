# Open PDF: always use the system file picker

Implements plan: [plans/20261114_094806_open_pdf_use_system_picker.md](../plans/20261114_094806_open_pdf_use_system_picker.md)

## Why

On a Xiaomi test phone (Android 10), **Open PDF** opened another installed app (a file
vault app) instead of the system file picker. That app is set as the default for "open a
document" and gives only short-lived access, so files picked through it showed
"Can't reopen file" in Recent files after Folio was closed.

## What changed

- `android/app/src/main/kotlin/in/sreerajp/pdfapp/MainActivity.kt`
  - New helper `systemPickerPackage(intent)`: asks Android which apps handle the request,
    keeps only system apps, and prefers a package ending in `.documentsui` (the built-in
    picker). Falls back to any other system app, then to `null`. Uses the new
    `ResolveInfoFlags` call on Android 13+ and the older call below that.
  - New helper `routeToSystemPicker(intent)`: sets the request's package to the system
    picker when one is found; otherwise leaves the request as it was, so the picker still
    opens (never a dead button).
  - Called in all five pickers, just before they start: `startPickPdf`, `startPickPdfs`
    (merge), `startPickCertificate`, `startPickImage` (signature picture) and
    `startPickFolder` (Device sync folder). The save picker (`ACTION_CREATE_DOCUMENT`) is
    unchanged; it already reached the system picker on the test phone.
  - Class comment updated.
- `android/app/src/main/AndroidManifest.xml` — two `<queries>` entries, so the helper can
  see the system picker on Android 11+:
  - `OPEN_DOCUMENT` with category `OPENABLE` and `mimeType="*/*"`;
  - `OPEN_DOCUMENT_TREE`.
- `docs/architecture.md` — the file-pick row now says open requests go straight to the
  system picker.
- `CHANGELOG.md` — one "Fixed" line under Unreleased.

## Security impact

Platform folder change. It narrows where open requests go (the built-in system picker
only). The two `<queries>` entries are narrow, declared queries; no `QUERY_ALL_PACKAGES`,
no new permission, no network, no storage widening.

## Checks

- `flutter analyze`: no issues.
- `flutter test`: not run; no Dart code changed, and the native pickers are not covered by
  Flutter tests.
- Kotlin compile and on-device checks: still to do by the user (plan "How to check",
  steps 0–6), on the Xiaomi phone (Android 10) and the Motorola phone (newer Android).
