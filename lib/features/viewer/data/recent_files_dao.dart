import 'package:pdfapp/core/constants/app_constants.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:sqflite/sqflite.dart';

/// Reads and writes the `recent_files` table (schema v2).
class RecentFilesDao {
  RecentFilesDao(this._db);

  final DatabaseExecutor _db;

  /// Recent files, newest first, capped at [AppConstants.recentFilesLimit].
  ///
  /// Each entry also carries its saved reading page ([RecentFile.lastPage]),
  /// joined from the reading-positions table, so Home can show progress. A
  /// LEFT JOIN keeps files that were never read past page 1.
  Future<List<RecentFile>> list() async {
    const files = AppConstants.tableRecentFiles;
    const positions = AppConstants.tableReadingPositions;
    final rows = await _db.rawQuery(
      '''
      SELECT f.*, p.last_page AS last_page
      FROM $files f
      LEFT JOIN $positions p ON p.fingerprint = f.fingerprint
      ORDER BY f.last_opened_at DESC
      LIMIT ?
      ''',
      [AppConstants.recentFilesLimit],
    );
    return rows.map(RecentFile.fromRow).toList();
  }

  Future<RecentFile?> byFingerprint(String fingerprint) async {
    final rows = await _db.query(
      AppConstants.tableRecentFiles,
      where: 'fingerprint = ?',
      whereArgs: [fingerprint],
      limit: 1,
    );
    return rows.isEmpty ? null : RecentFile.fromRow(rows.first);
  }

  /// Inserts or refreshes a recent entry (updates uri, name, size, timestamp).
  /// The file's reading position is kept (see [_save]).
  Future<void> upsert(RecentFile file) async {
    await _save(_db, file);
    await _trim();
  }

  /// Older entries for the same place as a file with [exceptFingerprint]:
  /// rows with a **different** fingerprint and the same [filePath] (when known)
  /// or one of [uris]. These are exactly the rows [upsertAtLocation] replaces.
  Future<List<RecentFile>> atLocation({
    required String exceptFingerprint,
    required Set<String> uris,
    String? filePath,
  }) async {
    final match = _locationMatch(exceptFingerprint, uris, filePath);
    final rows = await _db.query(
      AppConstants.tableRecentFiles,
      where: match.where,
      whereArgs: match.args,
      orderBy: 'last_opened_at DESC',
    );
    return rows.map(RecentFile.fromRow).toList();
  }

  /// Saves [file] as the one entry for its location, then refreshes the list.
  ///
  /// A file changed by another app has new content, so a new fingerprint and a
  /// new row. To keep one entry per file, rows with a **different** fingerprint
  /// at the same location are removed first: the same [RecentFile.filePath], or
  /// one of [uris] (the links this file was opened or stored with). Their
  /// reading positions go with them (FK cascade), so the changed file starts on
  /// page 1. A row with the same fingerprint is updated in place, so its
  /// reading position is kept.
  ///
  /// Removing and saving happen in one transaction when [_db] is a whole
  /// database, so a failure cannot leave the list half-updated.
  Future<void> upsertAtLocation(
    RecentFile file, {
    Set<String> uris = const {},
  }) async {
    final match = _locationMatch(file.fingerprint, {
      file.uri,
      ...uris,
    }, file.filePath);
    Future<void> run(DatabaseExecutor db) async {
      await db.delete(
        AppConstants.tableRecentFiles,
        where: match.where,
        whereArgs: match.args,
      );
      await _save(db, file);
    }

    final db = _db;
    if (db is Database) {
      await db.transaction(run);
    } else {
      await run(db);
    }
    await _trim();
  }

  /// Stores the page count once the document is opened.
  Future<void> setPageCount(String fingerprint, int pageCount) async {
    await _db.update(
      AppConstants.tableRecentFiles,
      {'page_count': pageCount},
      where: 'fingerprint = ?',
      whereArgs: [fingerprint],
    );
  }

  /// Removes an entry. Its reading position is removed too (FK cascade).
  Future<void> remove(String fingerprint) async {
    await _db.delete(
      AppConstants.tableRecentFiles,
      where: 'fingerprint = ?',
      whereArgs: [fingerprint],
    );
  }

  /// Clears all recent files.
  Future<void> clearAll() async {
    await _db.delete(AppConstants.tableRecentFiles);
  }

  // Update the row in place, or insert it when there is none.
  //
  // Not INSERT OR REPLACE: SQLite carries out REPLACE by deleting the old row,
  // and with foreign keys ON that delete cascades to `reading_positions`, so
  // every reopen would lose the saved page. Not INSERT ... ON CONFLICT DO
  // UPDATE either: that needs SQLite 3.24, and Android 8 (minSdk 26) ships
  // 3.18. Callers run this inside a transaction where it matters.
  static Future<void> _save(DatabaseExecutor db, RecentFile file) async {
    final row = file.toRow();
    final updated = await db.update(
      AppConstants.tableRecentFiles,
      row,
      where: 'fingerprint = ?',
      whereArgs: [file.fingerprint],
    );
    if (updated == 0) {
      await db.insert(AppConstants.tableRecentFiles, row);
    }
  }

  // The one "same place, different content" rule, shared by [atLocation] and
  // [upsertAtLocation]. A NULL path never matches (NULL = NULL is not true in
  // SQL), so two files with no known path are told apart by link only.
  ({String where, List<Object?> args}) _locationMatch(
    String exceptFingerprint,
    Set<String> uris,
    String? filePath,
  ) {
    final links = uris.toList();
    final byLink = links.isEmpty
        ? '0'
        : 'uri IN (${List.filled(links.length, '?').join(', ')})';
    return (
      where: filePath == null
          ? 'fingerprint != ? AND $byLink'
          : 'fingerprint != ? AND ($byLink OR file_path = ?)',
      args: [exceptFingerprint, ...links, ?filePath],
    );
  }

  // Keeps the table bounded: delete everything past the newest N.
  Future<void> _trim() async {
    await _db.rawDelete(
      '''
      DELETE FROM ${AppConstants.tableRecentFiles}
      WHERE fingerprint NOT IN (
        SELECT fingerprint FROM ${AppConstants.tableRecentFiles}
        ORDER BY last_opened_at DESC
        LIMIT ?
      )
      ''',
      [AppConstants.recentFilesLimit],
    );
  }
}
