import 'dart:async';

import 'package:pdfapp/core/platform/open_document_channel.dart';
import 'package:pdfapp/core/storage/fingerprint.dart';
import 'package:pdfapp/features/viewer/data/reading_position_dao.dart';
import 'package:pdfapp/features/viewer/data/recent_files_dao.dart';
import 'package:pdfapp/features/viewer/data/thumbnail_cache.dart';
import 'package:pdfapp/features/viewer/domain/pdf_document_ref.dart';
import 'package:pdfapp/features/viewer/domain/reading_position.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:pdfapp/features/viewer/domain/view_mode.dart';

/// Coordinates opening PDFs and remembering them.
///
/// It joins the native open channel, the content fingerprint, and the two DAOs
/// so the presentation layer has one simple surface: open a document (picker,
/// recents, or intent), list/remove recents, and load/save reading positions.
class PdfRepository {
  PdfRepository({
    required this.channel,
    required this.recentFilesDao,
    required this.readingPositionDao,
    this.thumbnails,
  });

  final OpenDocumentChannel channel;
  final RecentFilesDao recentFilesDao;
  final ReadingPositionDao readingPositionDao;

  /// Page-1 pictures for Home. Optional so tests can leave it out.
  final ThumbnailCache? thumbnails;

  /// Opens the system picker. Returns the prepared document, or null if the
  /// user cancelled.
  Future<PdfDocumentRef?> openWithPicker() async {
    final opened = await channel.pickPdf();
    if (opened == null) return null;
    return _prepare(opened);
  }

  /// Reopens a file from the recents list (re-copies from its stored URI).
  Future<PdfDocumentRef> openFromRecent(RecentFile recent) async {
    final opened = await channel.resolveToCache(recent.uri);
    return _prepare(opened);
  }

  /// Lets the user pick a recent file again when it can no longer be reopened
  /// (usually because short "Open with" access ended). The picker starts near
  /// the old file where Android allows it. Picking the same file refreshes the
  /// same recent entry, since entries are keyed by content. Returns null if the
  /// user cancelled.
  Future<PdfDocumentRef?> relocateRecent(RecentFile recent) async {
    final opened = await channel.pickPdf(initialUri: recent.uri);
    if (opened == null) return null;
    return _prepare(opened);
  }

  /// Prepares a document handed to us by an "Open with" / share intent.
  Future<PdfDocumentRef> openFromIntent(OpenedDocument opened) =>
      _prepare(opened);

  /// Fingerprints the cached file, records/refreshes the recent entry, and
  /// returns the ref the viewer opens.
  ///
  /// An older entry for the same file location (same path in shared storage,
  /// or same link) but different content is replaced, so a file changed by
  /// another app shows once on Home and opens on page 1.
  Future<PdfDocumentRef> _prepare(OpenedDocument opened) async {
    final fingerprint = await Fingerprint.ofFile(opened.cachePath);
    final existing = await recentFilesDao.byFingerprint(fingerprint);
    final filePath = opened.filePath ?? existing?.filePath;
    var uri = await _uriToRemember(opened, existing);
    if (uri == opened.uri && !opened.hasLastingAccess) {
      uri =
          await _lastingLinkAtSamePlace(fingerprint, opened.uri, filePath) ??
          uri;
    }
    await recentFilesDao.upsertAtLocation(
      RecentFile(
        fingerprint: fingerprint,
        uri: uri,
        displayName: opened.displayName,
        sizeBytes: opened.sizeBytes,
        pageCount: existing?.pageCount,
        lastOpenedAt: DateTime.now(),
        filePath: filePath,
      ),
      uris: {opened.uri},
    );
    return PdfDocumentRef(
      fingerprint: fingerprint,
      uri: opened.uri,
      displayName: opened.displayName,
      sizeBytes: opened.sizeBytes,
      cachePath: opened.cachePath,
      pageCount: existing?.pageCount,
    );
  }

  /// The link to store for reopening later. A short-lived "Open with" link must
  /// not replace an older link that still works after a restart.
  Future<String> _uriToRemember(
    OpenedDocument opened,
    RecentFile? existing,
  ) async {
    if (opened.hasLastingAccess ||
        existing == null ||
        existing.uri == opened.uri) {
      return opened.uri;
    }
    return await channel.hasLastingAccess(existing.uri)
        ? existing.uri
        : opened.uri;
  }

  /// A link that still works after a restart, taken from an older entry at the
  /// same place (the entry about to be replaced), or null.
  ///
  /// A file changed by another app has a new fingerprint, so
  /// [_uriToRemember] cannot see the old entry. If this open came through a
  /// short "Open with" link, the old entry's lasting picker link would be lost
  /// with it, and the entry could not reopen after a restart. That link points
  /// to the same place, so it now opens the changed file.
  Future<String?> _lastingLinkAtSamePlace(
    String fingerprint,
    String openedUri,
    String? filePath,
  ) async {
    final older = await recentFilesDao.atLocation(
      exceptFingerprint: fingerprint,
      uris: {openedUri},
      filePath: filePath,
    );
    for (final entry in older) {
      if (entry.uri != openedUri && await channel.hasLastingAccess(entry.uri)) {
        return entry.uri;
      }
    }
    return null;
  }

  /// The recent files, newest first. Also removes thumbnails left behind by
  /// entries that are gone (trimmed, or replaced by a changed file).
  Future<List<RecentFile>> recents() async {
    final list = await recentFilesDao.list();
    final cache = thumbnails;
    if (cache != null) {
      unawaited(cache.removeAllExcept({for (final f in list) f.fingerprint}));
    }
    return list;
  }

  /// Removes a recent entry and its thumbnail.
  Future<void> removeRecent(String fingerprint) async {
    await recentFilesDao.remove(fingerprint);
    await thumbnails?.remove(fingerprint);
  }

  /// Clears every recent entry and every thumbnail.
  Future<void> clearRecents() async {
    await recentFilesDao.clearAll();
    await thumbnails?.clear();
  }

  Future<void> clearReadingPositions() => readingPositionDao.clearAll();

  Future<void> recordPageCount(String fingerprint, int pageCount) =>
      recentFilesDao.setPageCount(fingerprint, pageCount);

  Future<ReadingPosition?> positionFor(String fingerprint) =>
      readingPositionDao.byFingerprint(fingerprint);

  Future<void> savePosition({
    required String fingerprint,
    required int lastPage,
    required PdfViewMode viewMode,
  }) => readingPositionDao.save(
    ReadingPosition(
      fingerprint: fingerprint,
      lastPage: lastPage,
      viewMode: viewMode,
      updatedAt: DateTime.now(),
    ),
  );

  /// The content that launched the app via "Open with" / share, if any. May be
  /// a PDF for the viewer, or pictures/text for the Phase 6 Import screen.
  Future<IncomingContent?> launchIntent() => channel.initialIntent();

  /// Content shared while the app is running.
  Stream<IncomingContent> get incoming => channel.incoming;
}
