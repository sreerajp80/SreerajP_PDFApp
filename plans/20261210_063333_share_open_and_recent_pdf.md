# Share the open PDF and recent PDFs to other apps

**Status:** completed

## Issue

The user cannot send a PDF from Folio to another app (WhatsApp, Gmail, Files, Drive …).

- Share already works for **new files the app makes** (page tools, extraction, sign,
  printer import). They call `ShareService.shareFiles`, which uses the native
  `shareFiles` method (Android share sheet through `FileProvider`).
- The **open PDF** has no Share item in the viewer menu. It has only "Send to nearby
  phone".
- A **recent file** has no Share item in its long-press sheet either.

Two smaller problems are also in the way:

1. The viewer reads a cache copy named `<timestamp>_<name>.pdf`, and the native copy
   code also changes every non-English letter to `_`. If we share that copy as it is,
   the other app shows a name like `1765301234567_____.pdf` (a Malayalam name is lost).
2. The native share sheet title is the hard-coded English text "Share via", so it is not
   localized. This affects every Share button in the app.

## Behaviour (agreed with the user)

- **Share** is in the viewer's overflow menu, and in the long-press sheet of a recent
  file (Home shelf, Continue reading card, All recents, which all use the same sheet).
- The file is shared **as it is stored**. Anything that is part of the PDF (including
  notes and highlights that were exported into the PDF) goes with it. The app's own
  overlay notes, which live in the app's database, are not added. That is the normal
  behaviour of a share, and "Export / Flatten annotations" already exists for anyone who
  wants their notes inside the file.
- The other app sees the **real file name**, for example `Invoice.pdf` or
  `ഗ്രന്ഥം.pdf`, not the cache name.
- If a recent file can no longer be read (it was moved or deleted, or access was lost),
  a snackbar shows the existing friendly message `errorShareFailed`. The app never crashes
  and the button is never dead.

## Files to change

- `lib/features/extraction/data/share_service.dart`: add `sharePdf(...)`.
- `lib/core/platform/open_document_channel.dart`: pass an optional share-sheet `title` to
  `shareFiles`.
- `android/app/src/main/kotlin/in/sreerajp/pdfapp/MainActivity.kt`: use the `title`
  argument for the chooser and keep "Share via" only as a fallback. No other native change.
- `lib/core/storage/cache_service.dart`: add the new `shared` folder to `workingDirs`, so
  copies older than 24 hours are removed at startup.
- `lib/features/viewer/presentation/viewer_screen.dart`: new `_ViewerMenu.share` item
  (icon `Icons.share_outlined`, text `actionShare`), placed next to "Send to nearby phone".
- `lib/features/viewer/presentation/widgets/recent_file_opener.dart`: new
  `_RecentAction.share` tile in `_RecentActionsSheet`, plus its handler.
- `test/features/extraction/data/share_service_test.dart` (new): tests for `sharePdf`.
- `test/core/lifecycle/app_lifecycle_service_test.dart` (holds the existing
  `clearStaleWorkingFiles` tests): add a case checking that old files in `shared/` are removed.
- `docs/features.md`: describe Share for the open PDF and recent files.

No new strings. `actionShare` and `errorShareFailed` already exist in `en`, `ml` and `sa`.

## Fix

1. **`ShareService.sharePdf`**
   `Future<void> sharePdf({required String displayName, String? cachePath, String? uri, String? sheetTitle})`
   - Gets the source file: `cachePath` if given (the open PDF), otherwise
     `OpenDocumentChannel.resolveToCache(uri)` (a recent file).
   - Empties `<temp>/shared/`, then copies the source to
     `<temp>/shared/<clean name>.pdf`. The name is cleaned with the existing
     `OutputFileName.baseOf`, which keeps Malayalam and Sanskrit letters and removes only
     characters that are not allowed in file names. The folder is emptied before each new
     share, not just after one, because the receiving app may read the file later.
   - Calls `shareFiles([copy], mimeType: 'application/pdf', title: sheetTitle)`.
   - Errors are re-thrown as the app's own `StorageException`, so the caller can show
     `errorShareFailed`. The file contents and the password are never logged; only the
     error type is logged.
   - The temp folder and the copy step are injectable so they can be tested.
2. **Viewer menu**: `_sharePdf()` calls `sharePdf(cachePath: docRef.cachePath, …)`. It
   works even when the PDF came from another app's "Open with" and that app's short-lived
   access has ended, because the cache copy is ours.
3. **Recent sheet**: `_RecentAction.share` calls `sharePdf(uri: file.uri, …)` and shows
   `errorShareFailed` in a snackbar on failure.
4. **Share sheet title**: Dart passes `l10n.actionShare`. Kotlin uses it in
   `Intent.createChooser`. The other existing Share buttons keep working unchanged and can
   pass the title later.
5. **Tests** (`flutter_test`, fake channel, temp dir):
   - Shared copy has the clean display name (`Invoice.pdf`, Malayalam name kept, unsafe
     characters replaced, `.pdf` not doubled).
   - Its bytes equal the source's bytes. The source is not changed (copy-on-write).
   - An old file in `shared/` is removed before a new share.
   - The `uri` path calls `resolveToCache`. A failure becomes `StorageException`.
   - `shareFiles` gets `application/pdf` and the title.
6. Run `dart format .`, `flutter analyze` and `flutter test`. Then the user tests on a
   test phone with a **dev** build (the WhatsApp, Gmail and Files share targets; a
   Malayalam file name; a recent file that was deleted).
7. Update `docs/features.md`, then write the change log.

## Not in this change (possible follow-up)

- A "Share with my notes" option that flattens the app's overlay notes into a temporary
  copy before sharing. It can be added later if wanted.
- Sharing several recent files at once from the All recents selection mode.

## Security impact

Small, and within current rules. There is no new permission, no new package and no
network use. The shared copy is in the app's private cache and is exposed only through the
existing `FileProvider`, with a one-time read grant (`FLAG_GRANT_READ_URI_PERMISSION`)
for the app the user picks. The copy is removed at the next share, or at startup after
24 hours. Clearing the cache in Settings also removes it. A password-protected PDF is
shared still encrypted, exactly as stored. No password is ever involved.
