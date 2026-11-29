# Change log: one Recent entry per file location

Implements plan: [plans/20261126_141611_recent_files_same_location.md](../plans/20261126_141611_recent_files_same_location.md)

## Problem

A PDF changed by another app (same name, same place) showed twice on the Home Recent list.
`recent_files` is keyed by the content fingerprint, so new content made a new row and the
old row stayed.

## What changed

### Native (Android)

- `android/app/src/main/kotlin/in/sreerajp/pdfapp/MainActivity.kt`
  - `pdfPayload` now also sends `filePath`. This one function builds the payload for the
    picker, multi-pick, reopen-from-recent and "Open with", so every route gets it.
  - New `sharedStoragePathOf(uri)`: opens the link read-only and reads where the open file
    descriptor points (`Os.readlink("/proc/self/fd/<n>")`). Any error gives `null`. The
    path is never logged.
- `android/app/src/main/kotlin/in/sreerajp/pdfapp/SharedStoragePath.kt` (new)
  - `normalizeSharedStoragePath(raw)`: maps the different mount views of the same file
    (`/mnt/runtime/*/emulated/`, `/mnt/user/<n>/emulated/`, `/data/media/<n>/`, SD-card
    forms, and others) to the `/storage/...` form. Anything else (pipes, private folders)
    gives `null`.

### Dart

- `lib/core/platform/open_document_channel.dart`: `OpenedDocument.filePath` (nullable,
  read from the payload).
- `lib/features/viewer/domain/recent_file.dart`: `filePath` field, mapped to `file_path`.
- `lib/core/storage/migrations.dart`: migration **v6** adds the nullable `file_path` column
  to `recent_files` and an index on it.
- `lib/core/constants/app_constants.dart`: `databaseVersion = 6`.
- `lib/features/viewer/data/recent_files_dao.dart`: new `upsertAtLocation(file, uris:)`.
  In one transaction it removes rows with a **different** fingerprint that have the same
  `file_path`, or one of the given links, and then saves the new row. The removed rows'
  reading positions go with them (existing FK cascade), so the changed file opens on
  page 1, as the user chose.
- `lib/features/viewer/data/pdf_repository.dart`: `_prepare` uses `upsertAtLocation`. It
  passes the link the file was opened with as well as the link being stored, and keeps a
  known path when a later open has none.
- Device sync (`file_transfer_services.dart`) is unchanged. It stores no path.

### Small difference from the plan

The plan said to match by link only "when there is no path". The code matches by path **or**
link. The same document link always means the same place, so this is safe, and it also
merges an old row that was saved with a short "Open with" link before it had a path.

### Tests

- `test/core/storage/migration_v6_test.dart` (new): a fresh database is v6 and has the column
  and index; upgrading v5 → v6 keeps recents and reading positions, with `file_path` NULL; a
  path can be stored after the upgrade.
- `test/core/storage/migration_v5_test.dart`: the fresh-create check now compares with
  `AppConstants.databaseVersion` (like the v2–v4 tests) instead of a fixed `5`.
- `test/features/viewer/data/recent_files_dao_test.dart`: 8 new tests (path stored; changed
  file at the same path replaces the old row; same link with no path; extra link; different
  places both kept; NULL paths never match each other; same content refreshes; the old
  reading position is removed).
- `test/features/viewer/data/pdf_repository_test.dart`: changed file → one entry and no
  saved page; same link with no path → one entry; no path and different links → two
  (known limit); a known path is kept.
- `test/core/platform/incoming_content_test.dart`: `filePath` is read when sent and is
  `null` when missing.

### Docs

- `docs/architecture.md`: schema v6 row, the index, a note on one entry per file location.
- `docs/security.md`: the stored shared-storage path, how it is read, and that it is never
  used to open files and never logged.
- `docs/features.md`: "One entry per file", with its limits.

## Security impact

Storage only. No new permission and no network use. The private database now holds the
shared-storage path of opened PDFs. It is read from a file the user already gave the app,
used only for comparing entries, never logged, and cleared by "Clear recent files" and
"Delete all data" (same table).

## Checks

- `dart format lib test`: one test file reformatted.
- `flutter analyze`: no issues.
- `flutter test`: all 681 tests passed (before amendment 1).

## Amendment 1 — keep the lasting link (approved after the first phone test)

The first phone test found that the merged entry could not reopen after a restart. The old
row held the lasting picker link. The edited file came through "Open with" (a short link)
with a new fingerprint, so `_uriToRemember` could not see the old row, and only the short
link was kept.

- `lib/features/viewer/data/recent_files_dao.dart`: new `atLocation(...)`, which returns the
  rows `upsertAtLocation` would replace. Both now use one private match rule
  (`_locationMatch`), so they cannot drift apart.
- `lib/features/viewer/data/pdf_repository.dart`: if the link to store is the short one just
  opened, `_lastingLinkAtSamePlace` checks the rows being replaced and reuses the first link
  that still has lasting access. The viewer still opens the link it was given.
- Tests: 2 new DAO tests for `atLocation`, and 3 new repository tests (lasting picker link
  kept after "Open with"; short link kept when the old link lost access; a new lasting link
  is stored as it is).

## Phone test (dev debug build, Android 10)

- The build compiled, including the new Kotlin code.
- The installed dev app's database was at v4. It upgraded to **v6**, and all existing rows
  were kept with `file_path` NULL.
- Picked `Download/Recent_Test.pdf` through the Vault Files picker. The stored path was
  `/storage/emulated/0/Download/Recent_Test.pdf`, so the `/proc/self/fd` lookup works on
  this phone.
- Saved page 10, replaced the file with an edited version, and opened it through the Files
  app's "Open with" (a different link). Result: one row, new fingerprint, same path, and
  the saved page was removed (the file starts on page 1).
- Before amendment 1: after a restart, tapping the entry showed "Can't reopen file".
- After amendment 1: the row kept the lasting picker link. After a full restart, tapping
  the entry opened the edited file. Home showed one entry.
- Cleanup: the test entry was removed in the app, the test file was deleted from the phone,
  and the Gradle and Kotlin daemons were stopped (leftovers were ended).

## Checks after amendment 1

- `dart format lib test`, `flutter analyze`: no issues.
- `flutter test`: all 686 tests passed.

## Still not verified

- Android 11+ (FUSE storage). `normalizeSharedStoragePath` maps the known FUSE mount forms,
  but only an Android 10 phone was available.
- The release (`prod`) build with R8/obfuscation. This change uses no reflection, so no
  problem is expected.

## Known limits

- Mail and chat streams have no path. The same file shared again by a different route can
  still show twice.
- Duplicates saved before this change are not merged automatically.
- Annotations stay linked to the old content (unchanged).
