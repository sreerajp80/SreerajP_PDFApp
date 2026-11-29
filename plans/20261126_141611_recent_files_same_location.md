# Plan: one Recent entry per file location

**Status:** completed

## The issue

When a user opens a PDF, it appears on the Home "Recent files" list. If the file is then
changed by another app (same name, same place) and opened again, the list shows **two
entries with the same name**.

### Why it happens

- `recent_files` uses the content fingerprint (`size:sha256`) as its primary key
  (`lib/core/storage/migrations.dart`, v2).
- `RecentFilesDao.upsert` replaces a row only when the key matches.
- A changed file has new bytes, so it gets a new fingerprint and a new row. Nothing links it
  to the old row, so the old row stays.

The fingerprint is still the right key for reading positions and annotations ("is this the
same content?"). But the Recent list needs a different rule: "one row per file location".

### What we found by testing on two phones (Android 10)

1. The same file gets a **different URI** for each way it is opened (Vault Files "Open with",
   Vault Files picker, Files app, Files app "Downloads"). The path part of each URI is
   written differently, and some providers use only an ID. So we cannot compare URIs or read
   a path out of them.
2. Replacing a file can give it a new inode, so an inode check does not work either.
3. **Adobe Acrobat** keeps one entry per file because it holds storage permission and works
   with real paths. With the permission removed, Adobe also showed duplicates.
4. **PDFgear** keeps one entry only for files opened from its own picker. It does not
   record "Open with" files at all.

## The fix

Store the file's real location next to each Recent row, when we can learn it without any
new permission, and use it to replace the older row for the same location.

1. **Check the path lookup works (first step, before the rest).** Add a native helper that
   reads the real path of the opened file through the open file descriptor
   (`/proc/self/fd/<n>`, read with `Os.readlink`). Try it on both test phones with the same
   ways of opening. If it does not give a usable path, stop and report. The URI-only part of
   step 4 can still go ahead if the user agrees.
2. **Native side.** In `pdfPayload` (`MainActivity.kt`), the one place that builds the PDF
   payload for the picker, multi-pick, reopen-from-recent and "Open with", add a `filePath`
   value. Keep it only when it is a shared-storage path (starts with `/storage/`, or a form
   the step 1 test shows to be the same place). Otherwise send `null` (streams from Gmail
   or WhatsApp, cloud files). Never log the path.
3. **Dart model.** Add a nullable `filePath` to `OpenedDocument` (read from the map,
   missing means `null`) and to `RecentFile` (`file_path` column).
4. **Database.** Add migration v6: `ALTER TABLE recent_files ADD COLUMN file_path TEXT;` plus
   an index on `file_path`. Raise `databaseVersion` to 6. Existing rows get `NULL`.
5. **DAO.** Add `RecentFilesDao.removeOtherVersions({fingerprint, uri, filePath})`. It
   deletes rows whose fingerprint is **different** and that have the same `file_path`
   (when we have a path), or, when there is no path, the same `uri`.
6. **Repository.** In `PdfRepository._prepare`, call `removeOtherVersions` before
   `upsert`, then save the row with its `filePath`. Do this inside one transaction so a
   failure cannot leave the list half-updated.
7. **Reading position (user's choice: start from page 1).** Do nothing extra. The old
   row's reading position is deleted with it (existing `ON DELETE CASCADE`), and the
   changed file opens on page 1.
8. **Device sync** (`file_transfer_services.dart`) keeps working unchanged. It saves no
   path (`null`), so the URI rule applies.

### Known limits (to note in the docs)

- Files shared as streams (Gmail, WhatsApp) have no path. Only the exact-URI rule applies to
  them, so the same file shared again by a different route can still show twice.
- Rows saved before this change have no path. Duplicates already on the list are not
  cleaned up automatically. The user can remove them with the Remove button.
- Annotations stay linked to the old content. They do not appear on the changed file. This
  is unchanged and out of scope.
- If a different file is later saved at the same path, it replaces the old entry. This is
  what users expect, and it is how Adobe behaves.

## Files to change

| File | Change |
|---|---|
| `android/app/src/main/kotlin/in/sreerajp/pdfapp/MainActivity.kt` | Path lookup helper; `filePath` in `pdfPayload` |
| `lib/core/platform/open_document_channel.dart` | `OpenedDocument.filePath` |
| `lib/features/viewer/domain/recent_file.dart` | `filePath` field, `fromRow` / `toRow` |
| `lib/core/storage/migrations.dart` | Migration v6 (column + index) |
| `lib/core/constants/app_constants.dart` | `databaseVersion = 6` |
| `lib/features/viewer/data/recent_files_dao.dart` | `removeOtherVersions(...)` |
| `lib/features/viewer/data/pdf_repository.dart` | Call it in `_prepare` (one transaction); save `filePath` |
| `test/core/storage/migration_v6_test.dart` (new) | v5 → v6 upgrade keeps rows; new column is `NULL` |
| `test/features/viewer/data/recent_files_dao_test.dart` | Same path / same URI / no match / same fingerprint kept |
| `test/features/viewer/data/pdf_repository_test.dart` | Changed file → one entry; two routes with same path → one entry; no path → URI rule |
| `test/core/platform/incoming_content_test.dart` | `filePath` read from the payload, missing → `null` |
| `docs/security.md` | File paths are now stored on the device; removed by "Delete all data" (same table) |
| `docs/features.md` | Recent list: one entry per file location; known limits |
| `docs/architecture.md` | Schema v6 note, if the schema is listed there |

No user-visible text changes, so no ARB changes.

## Security impact

Storage only. No new permission and no network use. The app now stores the shared-storage
path of opened PDFs in its private database. The path is read only from a file the user
already gave the app access to. The scoped-storage rule is kept: the path is never used to
open or browse files, only to compare entries. "Delete all data" already clears the
`recent_files` table. The path is never logged.

## Checks after the change

- `flutter gen-l10n` not needed (no ARB change).
- `dart format .`, `flutter analyze` (0 issues), `flutter test`.
- Manual test on a phone, by the user: open a file, change it in another app, open it again,
  and expect one entry on page 1. Then open the same file from the picker and from
  "Open with", and expect one entry.
- Stop the Gradle daemons after any build (`android\gradlew --stop`), then check that none
  are left.

## Amendment 1 — keep the lasting link when the old entry is replaced

### What the phone test found

The on-phone check (dev build, Android 10) showed that the main fix works:

- `/proc/self/fd` gave `/storage/emulated/0/Download/Recent_Test.pdf` for a file picked
  through the Vault Files picker, and the same path for the edited file opened through the
  Files app's "Open with".
- The old row was removed, the new row kept the same path, and the saved page went with
  the old row. Home showed one entry. The v4 → v6 upgrade kept all existing rows.

But it also found a gap:

- The old row held the **lasting** picker link. The new open came through "Open with", which
  gives only a **short** link. `_uriToRemember` keeps a lasting link only for a row with the
  **same fingerprint**. The changed file has a new fingerprint, so the new row stored the
  short link and the old lasting link was deleted with the old row.
- After an app restart, tapping the entry showed **"Can't reopen file"**. Before this change
  the user had a duplicate. Now they have one entry that cannot reopen, which is still not
  good enough.

### Fix

When the new open has no lasting access and there is no lasting link for this fingerprint,
look at the older rows **at the same location** (same path or same link, different
fingerprint), the ones about to be replaced. If one of them still has lasting access, store
**its** link in the new row. It is the same place, so that link now opens the changed file.

- `RecentFilesDao`: add `atLocation({filePath, uris, exceptFingerprint})`, which returns the
  rows that `upsertAtLocation` would remove (same matching rule, in one place).
- `PdfRepository._prepare`: after `_uriToRemember`, if the chosen link is the short one
  just opened, check those rows with `channel.hasLastingAccess` and reuse the first
  lasting link.
- If that old link has gone stale (for example, a provider that gives a new ID to a
  recreated file), reopening shows the existing "Find file" dialog. That is no worse than
  today.

### Files

| File | Change |
|---|---|
| `lib/features/viewer/data/recent_files_dao.dart` | `atLocation(...)`; `upsertAtLocation` shares its match rule |
| `lib/features/viewer/data/pdf_repository.dart` | Reuse a lasting link from the replaced row |
| `test/features/viewer/data/recent_files_dao_test.dart` | `atLocation` tests |
| `test/features/viewer/data/pdf_repository_test.dart` | Picker open, then changed file via "Open with" → the lasting link is kept; stale old link → the short link is kept |
| `change_log/20261126_143625_recent_files_same_location.md` | Add the phone-test results and this amendment |

### Security impact

None beyond the main plan. It reuses a link the app already holds lasting permission for.
No new permission and no new stored data.

### Checks

`dart format`, `flutter analyze`, `flutter test`, then repeat the phone test: picker open →
edit → "Open with" → restart → tap the entry. It should open.
