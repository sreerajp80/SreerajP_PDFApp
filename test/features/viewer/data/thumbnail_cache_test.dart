import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pdfapp/features/viewer/data/thumbnail_cache.dart';

void main() {
  late Directory root;
  late ThumbnailCache cache;

  setUp(() {
    root = Directory.systemTemp.createTempSync('thumbs_test');
    cache = ThumbnailCache(rootDir: () async => root);
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  final png = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

  test('safeName keeps letters and digits and replaces the rest', () {
    expect(ThumbnailCache.safeName('1234:abcDEF09'), '1234_abcDEF09');
    expect(ThumbnailCache.safeName('../x/y'), '___x_y');
  });

  test('no thumbnail before one is saved', () async {
    expect(await cache.fileFor('10:aa'), isNull);
  });

  test('savePng then fileFor finds it inside the thumbnails folder', () async {
    expect(await cache.savePng('10:aa', png), isTrue);
    final file = await cache.fileFor('10:aa');
    expect(file, isNotNull);
    expect(p.dirname(file!.path), p.join(root.path, ThumbnailCache.dirName));
    expect(file.readAsBytesSync(), png);
    // No half-written leftovers.
    expect(File('${file.path}.part').existsSync(), isFalse);
  });

  test('remove deletes only that thumbnail', () async {
    await cache.savePng('10:aa', png);
    await cache.savePng('20:bb', png);
    await cache.remove('10:aa');
    expect(await cache.fileFor('10:aa'), isNull);
    expect(await cache.fileFor('20:bb'), isNotNull);
  });

  test('removing a missing thumbnail is fine', () async {
    await cache.remove('nope');
  });

  test('clear deletes every thumbnail', () async {
    await cache.savePng('10:aa', png);
    await cache.savePng('20:bb', png);
    await cache.clear();
    expect(await cache.fileFor('10:aa'), isNull);
    expect(await cache.fileFor('20:bb'), isNull);
  });

  test('removeAllExcept keeps only the listed files', () async {
    await cache.savePng('10:aa', png);
    await cache.savePng('20:bb', png);
    await cache.savePng('30:cc', png);
    final removed = await cache.removeAllExcept({'20:bb'});
    expect(removed, 2);
    expect(await cache.fileFor('20:bb'), isNotNull);
    expect(await cache.fileFor('10:aa'), isNull);
    expect(await cache.fileFor('30:cc'), isNull);
  });

  test('removeAllExcept with no folder yet does nothing', () async {
    expect(await cache.removeAllExcept({'x'}), 0);
  });
}
