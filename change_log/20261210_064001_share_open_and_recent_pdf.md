# Share the open PDF and recent PDFs to other apps

Implements plan: `plans/20261210_063333_share_open_and_recent_pdf.md`

## What changed

- **Viewer menu:** a new **Share** item (next to "Send to nearby phone"). It shares the
  open PDF through the Android share sheet (WhatsApp, mail, Files, Drive …). It uses the
  viewer's own cache copy, so it still works after a short "Open with" access has ended.
- **Recent file long-press sheet** (Home shelf, Continue reading card, All recents): a new
  **Share** item. The file is read again from storage, and the busy bar shows while that
  happens. If the file was moved or deleted, or access ended, the existing message
  `errorShareFailed` is shown.
- **`ShareService.sharePdf`** (`lib/features/extraction/data/share_service.dart`): copies
  the PDF to `<temp>/shared/<clean name>.pdf` and shares that copy as `application/pdf`.
  The name is cleaned with the existing `OutputFileName.baseOf`, so Malayalam and Sanskrit
  letters are kept and the timestamp of the cache name is gone. A recent file's fresh
  cache copy is moved (not copied), so no extra file is left behind. Earlier shared copies
  are removed before each new share. The source is never changed. Errors become
  `StorageException`; only the error type is logged, never the file name or contents.
- **Localized share sheet title:** `OpenDocumentChannel.shareFiles` and
  `ShareService.shareFiles` take an optional `title`. `MainActivity.shareFiles` uses it in
  `Intent.createChooser` and keeps "Share via" only as a fallback. The two new Share actions
  pass `actionShare`. The older Share buttons are unchanged and still use the fallback.
- **Clean-up:** `shared` was added to `CacheService.workingDirs`, so shared copies older
  than 24 hours are removed at startup.
- **Docs:** `docs/features.md` describes Share and the long-press sheet's new item.

No new strings (`actionShare` and `errorShareFailed` already existed in `en`, `ml`, `sa`).
No new package, permission, or network use.

## Files

- `android/app/src/main/kotlin/in/sreerajp/pdfapp/MainActivity.kt`
- `lib/core/platform/open_document_channel.dart`
- `lib/core/storage/cache_service.dart`
- `lib/features/extraction/data/share_service.dart`
- `lib/features/viewer/presentation/viewer_screen.dart`
- `lib/features/viewer/presentation/widgets/recent_file_opener.dart`
- `test/features/extraction/data/share_service_test.dart` (new, 12 tests)
- `test/core/lifecycle/app_lifecycle_service_test.dart` (1 new test)
- `docs/features.md`

## Checks

- `dart format`: done.
- `flutter analyze`: no issues.
- `flutter test`: all 774 tests pass.
- Not yet checked on a phone: the Kotlin change compiles only in a Gradle build, and the
  real share targets (WhatsApp, Gmail, Files) need a manual test on a test phone with a
  **dev** build.

## Security impact

No new permission, package or network use. The shared copy stays in the app's private
cache and is exposed only through the existing `FileProvider` with a one-time read grant
for the app the user picks. A password-protected PDF is shared still encrypted, as stored.

## Not included (possible follow-ups)

- "Share with my notes" (flatten the overlay notes into a temporary copy before sharing).
- Sharing several recent files at once from the All recents selection mode.
