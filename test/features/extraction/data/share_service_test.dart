import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pdfapp/core/errors/app_exception.dart';
import 'package:pdfapp/core/platform/open_document_channel.dart';
import 'package:pdfapp/features/extraction/data/share_service.dart';

/// Records share calls and serves a fixed file for `resolveToCache`.
class _FakeChannel extends OpenDocumentChannel {
  final List<({List<String> paths, String? mimeType, String? title})> shares =
      [];

  /// What a shared file held at the moment it was handed to the share sheet.
  final List<String> sharedContents = [];

  /// The cache copy `resolveToCache` returns, or null to fail like a file
  /// that was moved or deleted.
  String? resolvedPath;
  String? resolvedUri;
  bool failShare = false;

  @override
  Future<OpenedDocument> resolveToCache(String uri) async {
    resolvedUri = uri;
    final path = resolvedPath;
    if (path == null) {
      throw const StorageException('This file could not be reopened.');
    }
    return OpenedDocument(
      uri: uri,
      displayName: 'ignored.pdf',
      sizeBytes: File(path).lengthSync(),
      cachePath: path,
    );
  }

  @override
  Future<void> shareFiles(
    List<String> paths, {
    String? mimeType,
    String? title,
  }) async {
    if (failShare) {
      throw const StorageException('Could not share files.');
    }
    shares.add((paths: paths, mimeType: mimeType, title: title));
    sharedContents.addAll(paths.map((path) => File(path).readAsStringSync()));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late _FakeChannel channel;
  late ShareService service;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('share_test');
    channel = _FakeChannel();
    service = ShareService(channel, tempDir: () async => temp);
  });
  tearDown(() => temp.deleteSync(recursive: true));

  String sharedDir() => p.join(temp.path, ShareService.sharedDirName);

  File makeSource(String name, String contents) =>
      File(p.join(temp.path, 'opened', name))
        ..createSync(recursive: true)
        ..writeAsStringSync(contents);

  group('sharePdf from the open document', () {
    test(
      'shares a copy with the real name, as a PDF, with the title',
      () async {
        final source = makeSource('1765301234567_Invoice.pdf', 'pdf-bytes');

        await service.sharePdf(
          displayName: 'Invoice.pdf',
          cachePath: source.path,
          sheetTitle: 'Share',
        );

        expect(channel.shares, hasLength(1));
        final share = channel.shares.single;
        expect(share.paths, [p.join(sharedDir(), 'Invoice.pdf')]);
        expect(share.mimeType, 'application/pdf');
        expect(share.title, 'Share');
        expect(channel.sharedContents.single, 'pdf-bytes');
      },
    );

    test('never changes or removes the source (copy-on-write)', () async {
      final source = makeSource('1_book.pdf', 'original');

      await service.sharePdf(displayName: 'book.pdf', cachePath: source.path);

      expect(source.existsSync(), isTrue);
      expect(source.readAsStringSync(), 'original');
    });

    test('keeps Malayalam and Sanskrit letters in the name', () async {
      final source = makeSource('1_x.pdf', 'x');

      await service.sharePdf(
        displayName: 'ഗ്രന്ഥം.pdf',
        cachePath: source.path,
      );
      expect(p.basename(channel.shares.last.paths.single), 'ഗ്രന്ഥം.pdf');

      await service.sharePdf(displayName: 'ग्रन्थः', cachePath: source.path);
      expect(p.basename(channel.shares.last.paths.single), 'ग्रन्थः.pdf');
    });

    test('replaces unsafe characters and does not double .pdf', () async {
      final source = makeSource('1_x.pdf', 'x');

      await service.sharePdf(displayName: 'a/b:c?.PDF', cachePath: source.path);

      expect(p.basename(channel.shares.single.paths.single), 'a_b_c_.pdf');
    });

    test('an empty name falls back to a plain one', () async {
      final source = makeSource('1_x.pdf', 'x');

      await service.sharePdf(displayName: '  ', cachePath: source.path);

      expect(p.basename(channel.shares.single.paths.single), 'document.pdf');
    });

    test('removes earlier shared copies before a new share', () async {
      final first = makeSource('1_first.pdf', 'first');
      final second = makeSource('2_second.pdf', 'second');

      await service.sharePdf(displayName: 'first.pdf', cachePath: first.path);
      await service.sharePdf(displayName: 'second.pdf', cachePath: second.path);

      final left = Directory(sharedDir())
          .listSync()
          .map((e) => p.basename(e.path))
          .toList();
      expect(left, ['second.pdf']);
    });

    test('a missing source becomes a StorageException', () async {
      expect(
        () => service.sharePdf(
          displayName: 'gone.pdf',
          cachePath: p.join(temp.path, 'opened', 'gone.pdf'),
        ),
        throwsA(isA<StorageException>()),
      );
    });

    test('a share sheet failure becomes a StorageException', () async {
      final source = makeSource('1_x.pdf', 'x');
      channel.failShare = true;

      expect(
        () => service.sharePdf(displayName: 'x.pdf', cachePath: source.path),
        throwsA(isA<StorageException>()),
      );
    });
  });

  group('sharePdf from a recent file', () {
    test('reads the file again and moves the fresh copy', () async {
      final resolved = makeSource('99_Report.pdf', 'from-storage');
      channel.resolvedPath = resolved.path;

      await service.sharePdf(
        displayName: 'Report.pdf',
        uri: 'content://docs/report',
      );

      expect(channel.resolvedUri, 'content://docs/report');
      expect(channel.shares.single.paths, [p.join(sharedDir(), 'Report.pdf')]);
      expect(channel.sharedContents.single, 'from-storage');
      // The throwaway cache copy was moved, not left behind.
      expect(resolved.existsSync(), isFalse);
    });

    test(
      'a file that was moved or deleted becomes a StorageException',
      () async {
        channel.resolvedPath = null;

        await expectLater(
          () => service.sharePdf(
            displayName: 'Lost.pdf',
            uri: 'content://docs/lost',
          ),
          throwsA(isA<StorageException>()),
        );
        expect(channel.shares, isEmpty);
      },
    );
  });

  group('OpenDocumentChannel.shareFiles', () {
    const method = MethodChannel('test.share');

    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(method, (call) async {
            calls.add(call);
            return null;
          });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(method, null),
    );

    test('sends the title when given', () async {
      await OpenDocumentChannel(method: method).shareFiles(
        ['/a.pdf'],
        mimeType: 'application/pdf',
        title: 'പങ്കുവെക്കുക',
      );

      expect(calls.single.method, 'shareFiles');
      expect(calls.single.arguments, {
        'paths': ['/a.pdf'],
        'mimeType': 'application/pdf',
        'title': 'പങ്കുവെക്കുക',
      });
    });

    test('leaves the title out when not given', () async {
      await OpenDocumentChannel(method: method).shareFiles(['/a.txt']);

      expect((calls.single.arguments as Map).containsKey('title'), isFalse);
    });
  });
}
