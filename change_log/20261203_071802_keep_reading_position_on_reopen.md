# Keep the reading position when a file is reopened

Implements: [plans/20261203_071131_keep_reading_position_on_reopen.md](../plans/20261203_071131_keep_reading_position_on_reopen.md)

## What was wrong

After a file was reopened from Home and the reader came back, Home showed the
file on the shelf instead of the "Continue reading" card. Two causes:

1. **Opening a file deleted its saved page.** `RecentFilesDao` wrote the
   `recent_files` row with `INSERT OR REPLACE`. SQLite does a REPLACE by deleting
   the old row and inserting a new one. Foreign keys are ON and
   `reading_positions` uses `ON DELETE CASCADE`, so each reopen also deleted the
   saved page. Resume then always started on page 1.
2. **Home reloaded too early.** Home reloads its list when the viewer route is
   popped, which is before the viewer's `dispose()` saves the last page.

## What changed

- `lib/features/viewer/data/recent_files_dao.dart`
  - New private `_save()`: `UPDATE ... WHERE fingerprint = ?`, and `INSERT` only
    when no row was updated. `upsert` and `upsertAtLocation` use it.
  - `INSERT ... ON CONFLICT DO UPDATE` was not used because it needs SQLite 3.24,
    and Android 8 (minSdk 26) ships 3.18.
  - The deliberate removal of an older entry with a *different* fingerprint at
    the same place (a changed file) is unchanged; that file still starts on
    page 1.
- `lib/features/viewer/presentation/providers.dart`
  - `RecentFilesNotifier.reloadQuietly()`: reloads without a loading state in
    between, so Home does not flash a spinner.
- `lib/features/viewer/presentation/viewer_screen.dart`
  - Keeps the recents notifier from `initState` (a `ref` must not be used in
    `dispose`). The final save in `dispose()` now reloads Home's list once the
    page is stored. The 1-second saves while reading do not reload Home.
- `test/features/viewer/data/recent_files_dao_test.dart`
  - New: `upsert` of a file already listed keeps its saved page.
  - New: `upsertAtLocation` of the same content keeps its reading position,
    view mode and page count.
  - Both new tests failed before the DAO fix and pass after it.
- `CHANGELOG.md`: one "Fixed" line under Unreleased.

No new strings, no schema change, no migration.

## Checks

- `dart format`: clean.
- `flutter analyze`: no issues.
- `flutter test`: all 725 tests pass.
- Not yet checked on a phone. Steps: open a file, go to page 5, go back → the
  card shows "Page 5 of 21". Tap Resume → it opens on page 5. Go back → the
  card is still shown.

## Not covered by a test

The "reload Home after the final save" step in the viewer has no widget test.
The viewer needs a real PDF engine (pdfrx), which the widget tests do not load.
