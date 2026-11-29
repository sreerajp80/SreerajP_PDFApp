import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/core/storage/app_database.dart';
import 'package:pdfapp/features/viewer/data/reading_position_dao.dart';
import 'package:pdfapp/features/viewer/data/recent_files_dao.dart';
import 'package:pdfapp/features/viewer/domain/reading_position.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:pdfapp/features/viewer/domain/view_mode.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDb;
  late RecentFilesDao dao;

  setUp(() async {
    appDb = AppDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await appDb.open();
    dao = RecentFilesDao(appDb.database);
  });

  tearDown(() => appDb.close());

  RecentFile file(String fp, int openedAtMs) => RecentFile(
    fingerprint: fp,
    uri: 'content://$fp',
    displayName: '$fp.pdf',
    sizeBytes: 100,
    lastOpenedAt: DateTime.fromMillisecondsSinceEpoch(openedAtMs),
  );

  test('upsert then read back by fingerprint', () async {
    await dao.upsert(file('a', 1000));
    final got = await dao.byFingerprint('a');
    expect(got, isNotNull);
    expect(got!.displayName, 'a.pdf');
    expect(got.uri, 'content://a');
  });

  test('list is newest-first', () async {
    await dao.upsert(file('old', 1000));
    await dao.upsert(file('new', 5000));
    final list = await dao.list();
    expect(list.map((f) => f.fingerprint), ['new', 'old']);
  });

  test('upsert refreshes an existing entry', () async {
    await dao.upsert(file('a', 1000));
    await dao.upsert(file('a', 9000));
    final list = await dao.list();
    expect(list, hasLength(1));
    expect(list.first.lastOpenedAt.millisecondsSinceEpoch, 9000);
  });

  test('setPageCount stores the count', () async {
    await dao.upsert(file('a', 1000));
    await dao.setPageCount('a', 42);
    expect((await dao.byFingerprint('a'))!.pageCount, 42);
  });

  test('remove deletes the entry', () async {
    await dao.upsert(file('a', 1000));
    await dao.remove('a');
    expect(await dao.byFingerprint('a'), isNull);
  });

  group('upsertAtLocation', () {
    const path = '/storage/emulated/0/Download/doc.pdf';

    RecentFile at(
      String fp, {
      String? uri,
      String? filePath,
      int openedAtMs = 1000,
    }) => RecentFile(
      fingerprint: fp,
      uri: uri ?? 'content://$fp',
      displayName: 'doc.pdf',
      sizeBytes: 100,
      lastOpenedAt: DateTime.fromMillisecondsSinceEpoch(openedAtMs),
      filePath: filePath,
    );

    test('stores the path', () async {
      await dao.upsertAtLocation(at('a', filePath: path));
      expect((await dao.byFingerprint('a'))!.filePath, path);
    });

    test('a changed file at the same path replaces the old entry', () async {
      await dao.upsertAtLocation(
        at('old', uri: 'content://picker/doc', filePath: path),
      );
      // Another app changed the file; it was then opened by a different link.
      await dao.upsertAtLocation(
        at('new', uri: 'content://files/doc', filePath: path, openedAtMs: 2000),
      );

      final list = await dao.list();
      expect(list.map((f) => f.fingerprint), ['new']);
    });

    test('with no path, a changed file with the same link replaces the old '
        'entry', () async {
      await dao.upsertAtLocation(at('old', uri: 'content://same'));
      await dao.upsertAtLocation(at('new', uri: 'content://same'));

      expect((await dao.list()).map((f) => f.fingerprint), ['new']);
    });

    test('an extra link given in uris also matches', () async {
      // The entry is stored with the lasting link, but this open came through
      // a short "Open with" link that the old row was saved with.
      await dao.upsertAtLocation(at('old', uri: 'content://short'));
      await dao.upsertAtLocation(
        at('new', uri: 'content://lasting'),
        uris: {'content://short'},
      );

      expect((await dao.list()).map((f) => f.fingerprint), ['new']);
    });

    test('different files at different places are both kept', () async {
      await dao.upsertAtLocation(
        at('a', filePath: '/storage/emulated/0/Download/a.pdf'),
      );
      await dao.upsertAtLocation(
        at('b', filePath: '/storage/emulated/0/Download/b.pdf'),
      );

      expect(await dao.list(), hasLength(2));
    });

    test('an entry with no path is not matched by another entry\'s missing '
        'path', () async {
      // NULL never equals NULL in SQL; two path-less files must not collapse.
      await dao.upsertAtLocation(at('a'));
      await dao.upsertAtLocation(at('b', filePath: path));

      expect(await dao.list(), hasLength(2));
    });

    test('the same content refreshes its own row', () async {
      await dao.upsertAtLocation(at('a', filePath: path));
      await dao.upsertAtLocation(at('a', filePath: path, openedAtMs: 9000));

      final list = await dao.list();
      expect(list, hasLength(1));
      expect(list.single.lastOpenedAt.millisecondsSinceEpoch, 9000);
    });

    test(
      'atLocation returns the rows upsertAtLocation would replace',
      () async {
        // Seed with plain upsert: upsertAtLocation would already merge them.
        await dao.upsert(
          at('samePath', uri: 'content://picker/doc', filePath: path),
        );
        await dao.upsert(
          at('sameLink', uri: 'content://short', openedAtMs: 2000),
        );
        await dao.upsert(
          at('other', filePath: '/storage/emulated/0/Download/other.pdf'),
        );
        await dao.upsert(at('self', filePath: path, uri: 'content://x'));

        final found = await dao.atLocation(
          exceptFingerprint: 'self',
          uris: {'content://short'},
          filePath: path,
        );

        // Newest first; never the file itself, never another place.
        expect(found.map((f) => f.fingerprint), ['sameLink', 'samePath']);
      },
    );

    test('atLocation with no path matches by link only', () async {
      await dao.upsertAtLocation(at('a', uri: 'content://a', filePath: path));

      final found = await dao.atLocation(
        exceptFingerprint: 'b',
        uris: {'content://b'},
      );

      expect(found, isEmpty);
    });

    test('the old reading position goes with the replaced entry', () async {
      final positions = ReadingPositionDao(appDb.database);
      await dao.upsertAtLocation(at('old', filePath: path));
      await positions.save(
        ReadingPosition(
          fingerprint: 'old',
          lastPage: 7,
          viewMode: PdfViewMode.continuous,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(1000),
        ),
      );

      await dao.upsertAtLocation(at('new', filePath: path));

      expect(await positions.byFingerprint('old'), isNull);
      expect(await positions.byFingerprint('new'), isNull);
    });
  });
}
