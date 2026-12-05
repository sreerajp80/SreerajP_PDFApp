# Keep the reading position when a file is reopened

**Status:** completed

Follow-up to [20261202_212451_library_find_tools_redesign.md](20261202_212451_library_find_tools_redesign.md).

## The issue

After a file is opened from Home and the reader comes back, Home shows the file on
the "On your shelf" row ("21 pages") instead of the "Continue reading" card. The
card only shows a file that has a saved page (`RecentFile.lastPage != null`), so
the saved page is gone.

There are two causes.

### Cause 1 — opening a file deletes its saved page (main cause)

Every open runs `RecentFilesDao.upsertAtLocation` (and `upsert`), which writes the
`recent_files` row with `ConflictAlgorithm.replace`, that is
`INSERT OR REPLACE`.

In SQLite, `INSERT OR REPLACE` does not update the old row. It **deletes** it and
inserts a new one. Foreign keys are ON (`AppDatabase._onConfigure`), and
`reading_positions.fingerprint` references `recent_files` with
`ON DELETE CASCADE`. So the delete also removes the file's reading position.

Effect: every time a file is reopened, its saved page is wiped. "Resume" then
starts on page 1, and Home has no page to show. This is a real data-loss bug, not
only a display bug: a reader on page 15 who reopens the file is put back on
page 1.

How sure: high. This is documented SQLite behaviour (the REPLACE delete runs the
foreign-key actions when foreign keys are on). The new DAO test below will prove it
before the fix and guard it after.

### Cause 2 — Home refreshes before the last page is saved

When the reader leaves the viewer, `guardedOpen` (in `recent_file_opener.dart`)
refreshes the recents list as soon as the route's `pushNamed` future completes.
That happens when the route is popped, which is **before** the viewer's
`dispose()` runs (dispose waits for the exit animation). The viewer saves its last
page in `dispose()` → `_flushSave()`, fire-and-forget. So Home can read the list
before the last page is written, and shows an old or missing page.

## The fix

1. **`RecentFilesDao`: a true update-or-insert, never a delete.**
   - Add a private helper `_save(DatabaseExecutor db, RecentFile file)`:
     `UPDATE recent_files SET … WHERE fingerprint = ?`; if no row was updated,
     `INSERT` (plain insert, no REPLACE).
   - `upsert` and `upsertAtLocation` use `_save` instead of
     `insert(... ConflictAlgorithm.replace)`.
   - Why not `INSERT … ON CONFLICT DO UPDATE`? It needs SQLite 3.24. The app's
     minSdk 26 (Android 8) ships SQLite 3.18, and sqflite uses the system SQLite.
     Update-then-insert works on every version.
   - The deliberate delete in `upsertAtLocation` (an older entry with a
     *different* fingerprint at the same place) stays as it is: that file's
     content changed, so starting on page 1 is correct.
   - The `upsert` call in `nearby_transfer/data/file_transfer_services.dart`
     gets the same fix for free (no change to that file).

2. **Viewer: refresh Home after the last save finishes.**
   - `viewer_screen.dart`: in `initState`, keep a reference to
     `recentFilesProvider.notifier` (a `ref` must not be used in `dispose`).
   - In `dispose`, the final save runs and, once it has finished, asks the
     notifier to reload the list.
   - `providers.dart` (`RecentFilesNotifier`): add `reloadQuietly()`, which
     reloads without first switching to the loading state, so Home does not
     flash a spinner after it has already drawn the list.
   - The 1-second timer saves while reading do **not** reload Home (no need).

## Files to change

- `lib/features/viewer/data/recent_files_dao.dart` — update-or-insert instead of
  `INSERT OR REPLACE`.
- `lib/features/viewer/presentation/providers.dart` — `reloadQuietly()`.
- `lib/features/viewer/presentation/viewer_screen.dart` — reload Home after the
  final save.
- `test/features/viewer/data/recent_files_dao_test.dart` — new tests:
  - `upsert` of an existing file keeps its reading position.
  - `upsertAtLocation` of the same fingerprint keeps its reading position.
  - `upsertAtLocation` of a changed file (new fingerprint, same place) still
    drops the old entry and its position (existing behaviour, kept).
- `CHANGELOG.md` — one line under the current unreleased entry.
- `change_log/<timestamp>_keep_reading_position_on_reopen.md` — after the work.

No new strings, so no ARB changes. No schema change, so no migration.

## Checks

- `flutter analyze` (0 issues), `flutter test`, `dart format .`.
- On the phone: open a file, go to page 5, back to Home → the card shows
  "Page 5 of 21". Tap Resume → opens on page 5. Back → the card is still shown.

## Security impact

None. Local database writes only; no change to permissions, network, or storage
locations.
