import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfapp/core/errors/app_exception.dart';
import 'package:pdfapp/core/files/output_file_name.dart';
import 'package:pdfapp/core/logging/app_logger.dart';
import 'package:pdfapp/core/platform/open_document_channel.dart';
import 'package:pdfapp/features/viewer/presentation/providers.dart';

/// Service to handle sharing files using the app's native file sharing channel.
class ShareService {
  ShareService(this._openChannel, {Future<Directory> Function()? tempDir})
    : _tempDir = tempDir ?? getTemporaryDirectory;

  final OpenDocumentChannel _openChannel;
  final Future<Directory> Function() _tempDir;

  /// The temp sub-folder that holds the copy of a PDF while it is shared.
  /// It is also listed in `CacheService.workingDirs`, so it is cleaned at startup.
  static const String sharedDirName = 'shared';

  /// Shares one or more files in [paths] via Android's native share sheet.
  ///
  /// [mimeType] is the optional type of files being shared (e.g. "image/png").
  /// [title] is the optional localized heading of the share sheet.
  Future<void> shareFiles(
    List<String> paths, {
    String? mimeType,
    String? title,
  }) {
    return _openChannel.shareFiles(paths, mimeType: mimeType, title: title);
  }

  /// Shares a text string using Android's native share sheet.
  Future<void> shareText(String text) {
    return _openChannel.shareText(text);
  }

  /// Shares a PDF the user already has (the open one, or a recent one) with
  /// another app, exactly as it is stored.
  ///
  /// Give [cachePath] for the open document (the viewer's own copy), or [uri]
  /// for a recent file, which is read again from storage. The file is copied
  /// to `<temp>/shared/<clean display name>.pdf` first, so the other app sees
  /// the real name (Malayalam and Sanskrit letters kept) instead of the cache
  /// name. The source file is never changed.
  ///
  /// Throws [StorageException] when the file cannot be read or shared.
  Future<void> sharePdf({
    required String displayName,
    String? cachePath,
    String? uri,
    String? sheetTitle,
  }) async {
    assert(
      cachePath != null || uri != null,
      'sharePdf needs a cachePath or a uri.',
    );
    try {
      final dir = Directory(p.join((await _tempDir()).path, sharedDirName));
      await _emptyDir(dir);
      final target = p.join(
        dir.path,
        '${OutputFileName.baseOf(displayName)}.pdf',
      );

      if (cachePath != null) {
        await File(cachePath).copy(target);
      } else {
        // A fresh cache copy made just for this share: move it, do not copy.
        final opened = await _openChannel.resolveToCache(uri!);
        await _moveFile(File(opened.cachePath), target);
      }

      await shareFiles(
        [target],
        mimeType: 'application/pdf',
        title: sheetTitle,
      );
    } on StorageException {
      rethrow;
    } catch (e) {
      // Only the error type is logged: never the file name or its contents.
      AppLogger.warning(
        'share_service: could not share a PDF (${e.runtimeType})',
      );
      throw StorageException('Could not share this PDF.', cause: e);
    }
  }

  /// Removes earlier shared copies. This runs before a new share, not after
  /// one, because the other app may read the file some time later.
  static Future<void> _emptyDir(Directory dir) async {
    if (await dir.exists()) {
      await for (final entity in dir.list(followLinks: false)) {
        try {
          await entity.delete(recursive: true);
        } on FileSystemException {
          // A file still in use is left for the startup clean-up.
        }
      }
    } else {
      await dir.create(recursive: true);
    }
  }

  /// Moves [source] to [target]. Falls back to copy-and-delete when a plain
  /// rename is not possible (for example across file systems).
  static Future<void> _moveFile(File source, String target) async {
    try {
      await source.rename(target);
    } on FileSystemException {
      await source.copy(target);
      await source.delete();
    }
  }
}

final shareServiceProvider = Provider<ShareService>(
  (ref) => ShareService(ref.watch(openDocumentChannelProvider)),
);
