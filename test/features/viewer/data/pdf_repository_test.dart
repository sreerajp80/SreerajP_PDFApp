import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/core/platform/open_document_channel.dart';
import 'package:pdfapp/core/storage/app_database.dart';
import 'package:pdfapp/core/storage/fingerprint.dart';
import 'package:pdfapp/features/viewer/data/pdf_repository.dart';
import 'package:pdfapp/features/viewer/data/reading_position_dao.dart';
import 'package:pdfapp/features/viewer/data/recent_files_dao.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:pdfapp/features/viewer/domain/view_mode.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A channel with no platform behind it. [lastingUris] are the links that
/// still have access after a restart; [nextPick] is what the picker returns.
class _FakeChannel extends OpenDocumentChannel {
  final Set<String> lastingUris = {};
  OpenedDocument? nextPick;
  String? lastPickInitialUri;

  @override
  Future<bool> hasLastingAccess(String uri) async => lastingUris.contains(uri);

  @override
  Future<OpenedDocument?> pickPdf({String? initialUri}) async {
    lastPickInitialUri = initialUri;
    return nextPick;
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDb;
  late RecentFilesDao recentDao;
  late _FakeChannel channel;
  late PdfRepository repo;
  late Directory tempDir;
  late String pdfPath;
  late String fingerprint;

  setUp(() async {
    appDb = AppDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await appDb.open();
    recentDao = RecentFilesDao(appDb.database);
    channel = _FakeChannel();
    repo = PdfRepository(
      channel: channel,
      recentFilesDao: recentDao,
      readingPositionDao: ReadingPositionDao(appDb.database),
    );
    tempDir = await Directory.systemTemp.createTemp('pdf_repo_test');
    pdfPath = '${tempDir.path}/doc.pdf';
    await File(pdfPath).writeAsString('%PDF-1.4 test bytes');
    fingerprint = await Fingerprint.ofFile(pdfPath);
  });

  tearDown(() async {
    await appDb.close();
    await tempDir.delete(recursive: true);
  });

  OpenedDocument opened(String uri, {bool lasting = false}) => OpenedDocument(
    uri: uri,
    displayName: 'doc.pdf',
    sizeBytes: 19,
    cachePath: pdfPath,
    hasLastingAccess: lasting,
  );

  Future<void> seedRecent(String uri) => recentDao.upsert(
    RecentFile(
      fingerprint: fingerprint,
      uri: uri,
      displayName: 'doc.pdf',
      sizeBytes: 19,
      lastOpenedAt: DateTime.fromMillisecondsSinceEpoch(1000),
    ),
  );

  test('a new file is stored with its own link', () async {
    await repo.openFromIntent(opened('content://short'));
    final got = await recentDao.byFingerprint(fingerprint);
    expect(got!.uri, 'content://short');
  });

  test('a short link does not replace a link that still works', () async {
    await seedRecent('content://picked');
    channel.lastingUris.add('content://picked');

    await repo.openFromIntent(opened('content://short'));

    final got = await recentDao.byFingerprint(fingerprint);
    expect(got!.uri, 'content://picked');
  });

  test('a short link replaces an old link that no longer works', () async {
    await seedRecent('content://old');

    await repo.openFromIntent(opened('content://short'));

    final got = await recentDao.byFingerprint(fingerprint);
    expect(got!.uri, 'content://short');
  });

  test('a lasting link always replaces the stored link', () async {
    await seedRecent('content://picked');
    channel.lastingUris.add('content://picked');

    await repo.openFromIntent(opened('content://new', lasting: true));

    final got = await recentDao.byFingerprint(fingerprint);
    expect(got!.uri, 'content://new');
  });

  test(
    'relocateRecent starts near the old file and updates the entry',
    () async {
      await seedRecent('content://old');
      final recent = (await recentDao.byFingerprint(fingerprint))!;
      channel.nextPick = opened('content://picked', lasting: true);

      final ref = await repo.relocateRecent(recent);

      expect(channel.lastPickInitialUri, 'content://old');
      expect(ref, isNotNull);
      final list = await recentDao.list();
      expect(list, hasLength(1));
      expect(list.single.uri, 'content://picked');
    },
  );

  group('a file changed by another app', () {
    const path = '/storage/emulated/0/Download/doc.pdf';
    late String changedPath;

    setUp(() async {
      // Same name and place, new bytes -> new fingerprint.
      changedPath = '${tempDir.path}/doc_changed.pdf';
      await File(changedPath).writeAsString('%PDF-1.4 test bytes, edited');
    });

    OpenedDocument openedAt(
      String uri,
      String cachePath, {
      String? filePath,
      bool lasting = false,
    }) => OpenedDocument(
      uri: uri,
      displayName: 'doc.pdf',
      sizeBytes: 19,
      cachePath: cachePath,
      hasLastingAccess: lasting,
      filePath: filePath,
    );

    test('shows once and starts from page 1 (same path)', () async {
      channel.nextPick = openedAt(
        'content://picker/doc',
        pdfPath,
        filePath: path,
        lasting: true,
      );
      final first = await repo.openWithPicker();
      await repo.savePosition(
        fingerprint: first!.fingerprint,
        lastPage: 5,
        viewMode: PdfViewMode.continuous,
      );

      // Opened again through "Open with": a different link, same place.
      final second = await repo.openFromIntent(
        openedAt('content://files/doc', changedPath, filePath: path),
      );

      final list = await recentDao.list();
      expect(list, hasLength(1));
      expect(list.single.fingerprint, second.fingerprint);
      expect(list.single.filePath, path);
      expect(await repo.positionFor(second.fingerprint), isNull);
      expect(await repo.positionFor(first.fingerprint), isNull);
    });

    test(
      'keeps the lasting picker link when reopened by "Open with"',
      () async {
        // Found on the phone: without this, the entry could not reopen after a
        // restart, because only the short "Open with" link was kept.
        channel.nextPick = openedAt(
          'content://picker/doc',
          pdfPath,
          filePath: path,
          lasting: true,
        );
        await repo.openWithPicker();
        channel.lastingUris.add('content://picker/doc');

        final second = await repo.openFromIntent(
          openedAt('content://files/doc', changedPath, filePath: path),
        );

        final list = await recentDao.list();
        expect(list, hasLength(1));
        expect(list.single.fingerprint, second.fingerprint);
        expect(list.single.uri, 'content://picker/doc');
        // The viewer still opens what it was just given.
        expect(second.uri, 'content://files/doc');
      },
    );

    test('keeps the short link when the old link no longer works', () async {
      channel.nextPick = openedAt(
        'content://picker/doc',
        pdfPath,
        filePath: path,
        lasting: true,
      );
      await repo.openWithPicker();
      // No lasting access any more (the user or the system took it back).

      await repo.openFromIntent(
        openedAt('content://files/doc', changedPath, filePath: path),
      );

      final list = await recentDao.list();
      expect(list, hasLength(1));
      expect(list.single.uri, 'content://files/doc');
    });

    test('a new lasting link is stored as it is', () async {
      channel.nextPick = openedAt(
        'content://picker/doc',
        pdfPath,
        filePath: path,
        lasting: true,
      );
      await repo.openWithPicker();
      channel.lastingUris.add('content://picker/doc');

      channel.nextPick = openedAt(
        'content://picker/doc2',
        changedPath,
        filePath: path,
        lasting: true,
      );
      await repo.openWithPicker();

      expect((await recentDao.list()).single.uri, 'content://picker/doc2');
    });

    test('shows once when there is no path but the link is the same', () async {
      await repo.openFromIntent(openedAt('content://same', pdfPath));
      await repo.openFromIntent(openedAt('content://same', changedPath));

      expect(await recentDao.list(), hasLength(1));
    });

    test(
      'with no path and a different link, both stay (known limit)',
      () async {
        await repo.openFromIntent(openedAt('content://mail/1', pdfPath));
        await repo.openFromIntent(openedAt('content://chat/2', changedPath));

        expect(await recentDao.list(), hasLength(2));
      },
    );
  });

  test('a known path is kept when a later open has none', () async {
    const path = '/storage/emulated/0/Download/doc.pdf';
    await repo.openFromIntent(
      OpenedDocument(
        uri: 'content://a',
        displayName: 'doc.pdf',
        sizeBytes: 19,
        cachePath: pdfPath,
        filePath: path,
      ),
    );
    await repo.openFromIntent(opened('content://a'));

    expect((await recentDao.byFingerprint(fingerprint))!.filePath, path);
  });

  test('relocateRecent returns null when the user cancels', () async {
    await seedRecent('content://old');
    final recent = (await recentDao.byFingerprint(fingerprint))!;

    expect(await repo.relocateRecent(recent), isNull);
    final got = await recentDao.byFingerprint(fingerprint);
    expect(got!.uri, 'content://old');
  });
}
