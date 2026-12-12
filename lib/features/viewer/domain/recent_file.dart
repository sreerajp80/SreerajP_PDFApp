/// One row of the recent-files list on Home.
///
/// Keyed to the content [fingerprint]. [uri] is the persistable identity used to
/// reopen; [pageCount] is null until the file has been opened at least once.
/// [filePath] is where the file lives in shared storage, when known (schema v6);
/// it keeps one entry per file location when the file's content changes.
///
/// [lastPage] is the page the reader last stopped on (from the
/// `reading_positions` table, joined by fingerprint). It is not a column of
/// `recent_files`, so [toRow] leaves it out.
class RecentFile {
  const RecentFile({
    required this.fingerprint,
    required this.uri,
    required this.displayName,
    required this.sizeBytes,
    required this.lastOpenedAt,
    this.pageCount,
    this.filePath,
    this.lastPage,
  });

  final String fingerprint;
  final String uri;
  final String displayName;
  final int sizeBytes;
  final int? pageCount;
  final DateTime lastOpenedAt;
  final String? filePath;

  /// The 1-based page the reader last stopped on, or null if never saved.
  final int? lastPage;

  /// How far the reader got, from 0 to 1, or null when it is not known
  /// (no saved page, or no page count yet). Page 1 of 1 counts as read.
  double? get progress {
    final pages = pageCount;
    final page = lastPage;
    if (pages == null || page == null || pages <= 0) return null;
    return (page / pages).clamp(0.0, 1.0);
  }

  /// [progress] as a whole percent (0–100), or null when not known.
  int? get progressPercent {
    final value = progress;
    return value == null ? null : (value * 100).round();
  }

  /// The same file with no reading position, for when the Reader setting
  /// "Remember position" is off: no saved page, so no progress either.
  RecentFile withoutPosition() => lastPage == null
      ? this
      : RecentFile(
          fingerprint: fingerprint,
          uri: uri,
          displayName: displayName,
          sizeBytes: sizeBytes,
          lastOpenedAt: lastOpenedAt,
          pageCount: pageCount,
          filePath: filePath,
        );

  factory RecentFile.fromRow(Map<String, Object?> row) => RecentFile(
    fingerprint: row['fingerprint']! as String,
    uri: row['uri']! as String,
    displayName: row['display_name']! as String,
    sizeBytes: (row['size_bytes']! as num).toInt(),
    pageCount: (row['page_count'] as num?)?.toInt(),
    lastOpenedAt: DateTime.fromMillisecondsSinceEpoch(
      (row['last_opened_at']! as num).toInt(),
    ),
    filePath: row['file_path'] as String?,
    lastPage: (row['last_page'] as num?)?.toInt(),
  );

  Map<String, Object?> toRow() => {
    'fingerprint': fingerprint,
    'uri': uri,
    'display_name': displayName,
    'size_bytes': sizeBytes,
    'page_count': pageCount,
    'last_opened_at': lastOpenedAt.millisecondsSinceEpoch,
    'file_path': filePath,
  };
}
