/// One row of the recent-files list on Home.
///
/// Keyed to the content [fingerprint]. [uri] is the persistable identity used to
/// reopen; [pageCount] is null until the file has been opened at least once.
/// [filePath] is where the file lives in shared storage, when known (schema v6);
/// it keeps one entry per file location when the file's content changes.
class RecentFile {
  const RecentFile({
    required this.fingerprint,
    required this.uri,
    required this.displayName,
    required this.sizeBytes,
    required this.lastOpenedAt,
    this.pageCount,
    this.filePath,
  });

  final String fingerprint;
  final String uri;
  final String displayName;
  final int sizeBytes;
  final int? pageCount;
  final DateTime lastOpenedAt;
  final String? filePath;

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
