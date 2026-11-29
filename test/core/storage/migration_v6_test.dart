import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/core/constants/app_constants.dart';
import 'package:pdfapp/core/storage/app_database.dart';
import 'package:pdfapp/core/storage/migrations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  Future<List<String>> columnsOf(DatabaseExecutor db, String table) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return [for (final r in rows) r['name']! as String];
  }

  Future<List<String>> indexNames(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index'",
    );
    return [for (final r in rows) r['name']! as String];
  }

  Future<Database> openAtV5() => databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 5,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON;');
      },
      onCreate: (db, version) async {
        for (var v = 1; v <= 5; v++) {
          await migrations[v]!(db);
        }
      },
    ),
  );

  test('fresh create is v6 and has the file_path column', () async {
    final appDb = AppDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final db = await appDb.open();

    expect(AppConstants.databaseVersion, 6);
    expect(await db.getVersion(), 6);
    expect(
      await columnsOf(db, AppConstants.tableRecentFiles),
      contains('file_path'),
    );
    expect(await indexNames(db), contains('idx_recent_files_file_path'));

    await appDb.close();
  });

  test('upgrade v5 -> v6 keeps recents and reading positions', () async {
    final db = await openAtV5();

    await db.insert(AppConstants.tableRecentFiles, {
      'fingerprint': 'fp1',
      'uri': 'content://x',
      'display_name': 'a.pdf',
      'size_bytes': 10,
      'page_count': 3,
      'last_opened_at': 1,
    });
    await db.insert(AppConstants.tableReadingPositions, {
      'fingerprint': 'fp1',
      'last_page': 2,
      'updated_at': 1,
    });
    expect(
      await columnsOf(db, AppConstants.tableRecentFiles),
      isNot(contains('file_path')),
    );

    await migrations[6]!(db);

    final rows = await db.query(AppConstants.tableRecentFiles);
    expect(rows, hasLength(1));
    expect(rows.single['uri'], 'content://x');
    expect(rows.single['page_count'], 3);
    expect(rows.single['file_path'], isNull);
    expect((await db.query(AppConstants.tableReadingPositions)).length, 1);
    expect(await indexNames(db), contains('idx_recent_files_file_path'));

    await db.close();
  });

  test('after the upgrade a row can store a path', () async {
    final db = await openAtV5();
    await migrations[6]!(db);

    await db.insert(AppConstants.tableRecentFiles, {
      'fingerprint': 'fp1',
      'uri': 'content://x',
      'display_name': 'a.pdf',
      'size_bytes': 10,
      'last_opened_at': 1,
      'file_path': '/storage/emulated/0/Download/a.pdf',
    });

    final rows = await db.query(AppConstants.tableRecentFiles);
    expect(rows.single['file_path'], '/storage/emulated/0/Download/a.pdf');

    await db.close();
  });
}
