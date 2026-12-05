import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/recent_thumbnail.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

/// "170 pages · 12% read", "170 pages", or null when nothing is known yet.
String? recentFileDetails(AppLocalizations l10n, RecentFile file) {
  final pages = file.pageCount;
  if (pages == null) return null;
  final percent = file.progressPercent;
  final count = l10n.descPageCount(pages);
  return percent == null ? count : '$count · ${l10n.descPercentRead(percent)}';
}

/// A row of recent files shown as page covers, scrolled sideways. Tap opens a
/// file; long-press shows its actions (send, remove).
class RecentShelf extends StatelessWidget {
  const RecentShelf({
    super.key,
    required this.files,
    required this.onOpen,
    required this.onLongPress,
    this.enabled = true,
  });

  final List<RecentFile> files;
  final ValueChanged<RecentFile> onOpen;
  final ValueChanged<RecentFile> onLongPress;
  final bool enabled;

  static const double coverWidth = 124;
  static const double coverHeight = 162;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      // Cover + gap + two lines of title + one line of details.
      height: coverHeight + 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: files.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) => _ShelfItem(
          file: files[index],
          onTap: enabled ? () => onOpen(files[index]) : null,
          onLongPress: enabled ? () => onLongPress(files[index]) : null,
        ),
      ),
    );
  }
}

class _ShelfItem extends StatelessWidget {
  const _ShelfItem({required this.file, this.onTap, this.onLongPress});

  final RecentFile file;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final details = recentFileDetails(l10n, file);

    return SizedBox(
      width: RecentShelf.coverWidth,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RecentThumbnail(
                fingerprint: file.fingerprint,
                width: RecentShelf.coverWidth,
                height: RecentShelf.coverHeight,
                radius: 12,
              ),
              const SizedBox(height: 8),
              Text(
                file.displayName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              if (details != null)
                Text(
                  details,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
