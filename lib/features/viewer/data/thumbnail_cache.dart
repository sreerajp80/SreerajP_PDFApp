import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfapp/core/logging/app_logger.dart';
import 'package:pdfrx/pdfrx.dart';

/// Small pictures of page 1 for the Home screen, one per recent file.
///
/// Kept in the app's private temporary folder, under [dirName], as
/// `<fingerprint>.png`. They are document content, so:
/// - the caller never asks for one for a password-protected PDF;
/// - each is removed with its recent entry, and all are removed when recents
///   or the app cache are cleared (the cache clean-up empties the whole temp
///   folder);
/// - nothing here is logged except that a step failed.
///
/// A thumbnail is a nice-to-have. Every failure is swallowed and reported as
/// "no thumbnail", so the caller shows a placeholder and never an error.
class ThumbnailCache {
  ThumbnailCache({Future<Directory> Function()? rootDir})
    : _rootDir = rootDir ?? getTemporaryDirectory;

  final Future<Directory> Function() _rootDir;

  /// The folder name inside the temp folder.
  static const String dirName = 'thumbnails';

  /// Width of a saved thumbnail, in pixels. About 2x the largest place it is
  /// shown, so it stays sharp on dense screens while staying small on disk.
  static const int targetWidth = 240;

  /// Fingerprints being written right now, so two calls never race.
  final Set<String> _inFlight = {};

  /// The thumbnail file for [fingerprint], or null when there is none.
  Future<File?> fileFor(String fingerprint) async {
    try {
      final file = await _fileFor(fingerprint);
      return file.existsSync() ? file : null;
    } catch (e) {
      AppLogger.warning('Thumbnail lookup failed', error: e);
      return null;
    }
  }

  /// Renders page 1 of [document] and saves it, unless a thumbnail for
  /// [fingerprint] already exists. Returns true when a new file was written.
  Future<bool> saveFirstPage(String fingerprint, PdfDocument document) async {
    if (document.pages.isEmpty || !_inFlight.add(fingerprint)) return false;
    ui.Image? image;
    try {
      final file = await _fileFor(fingerprint);
      if (file.existsSync()) return false;
      final page = document.pages.first;
      if (page.width <= 0 || page.height <= 0) return false;
      const width = targetWidth;
      final height = (width * page.height / page.width).round().clamp(1, 4096);
      image = await page.renderForDisplay(
        width: width,
        height: height,
        fullWidth: width.toDouble(),
        fullHeight: height.toDouble(),
        backgroundColor: 0xFFFFFFFF,
        annotationRenderingMode: PdfAnnotationRenderingMode.annotation,
      );
      if (image == null) return false;
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return false;
      return await savePng(fingerprint, data.buffer.asUint8List());
    } catch (e) {
      AppLogger.warning('Thumbnail render failed', error: e);
      return false;
    } finally {
      image?.dispose();
      _inFlight.remove(fingerprint);
    }
  }

  /// Saves already-encoded PNG bytes for [fingerprint]. Written to a temporary
  /// name first, then renamed, so a half-written file is never shown.
  Future<bool> savePng(String fingerprint, Uint8List png) async {
    try {
      final file = await _fileFor(fingerprint);
      await file.parent.create(recursive: true);
      final part = File('${file.path}.part');
      await part.writeAsBytes(png, flush: true);
      await part.rename(file.path);
      return true;
    } catch (e) {
      AppLogger.warning('Thumbnail save failed', error: e);
      return false;
    }
  }

  /// Deletes the thumbnail for [fingerprint], if any.
  Future<void> remove(String fingerprint) async {
    try {
      final file = await _fileFor(fingerprint);
      if (file.existsSync()) await file.delete();
    } catch (e) {
      AppLogger.warning('Thumbnail delete failed', error: e);
    }
  }

  /// Deletes every thumbnail.
  Future<void> clear() async {
    try {
      final dir = await _dir();
      if (dir.existsSync()) await dir.delete(recursive: true);
    } catch (e) {
      AppLogger.warning('Thumbnail clear failed', error: e);
    }
  }

  /// Deletes thumbnails whose file is no longer in [keep] (a set of
  /// fingerprints), e.g. after the recents list trimmed old entries. Returns
  /// how many files were removed.
  Future<int> removeAllExcept(Set<String> keep) async {
    var removed = 0;
    try {
      final dir = await _dir();
      if (!dir.existsSync()) return 0;
      final keepNames = {for (final f in keep) '${safeName(f)}.png'};
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is! File) continue;
        if (keepNames.contains(p.basename(entity.path))) continue;
        try {
          entity.deleteSync();
          removed++;
        } catch (_) {
          // A locked file is left for the next sweep.
        }
      }
    } catch (e) {
      AppLogger.warning('Thumbnail sweep failed', error: e);
    }
    return removed;
  }

  /// A file-name-safe form of a fingerprint (`"<size>:<sha256>"`): every
  /// character other than a letter or digit becomes `_`. The fingerprint's
  /// own shape keeps this one-to-one, and it can never climb out of the
  /// folder (no `/`, `\` or `.`).
  static String safeName(String fingerprint) =>
      fingerprint.replaceAll(RegExp('[^A-Za-z0-9]'), '_');

  Future<Directory> _dir() async =>
      Directory(p.join((await _rootDir()).path, dirName));

  Future<File> _fileFor(String fingerprint) async =>
      File(p.join((await _dir()).path, '${safeName(fingerprint)}.png'));
}
