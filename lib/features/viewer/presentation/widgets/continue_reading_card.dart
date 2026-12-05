import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/recent_thumbnail.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

/// Home's large card for the file the reader was last reading: its first
/// page, title, "Page 7 of 19", a progress bar, and two buttons — Resume
/// (open at the saved page) and Listen (open and start reading aloud).
///
/// Colours come from the theme, so every theme mode and accent works.
class ContinueReadingCard extends StatelessWidget {
  const ContinueReadingCard({
    super.key,
    required this.file,
    required this.onResume,
    required this.onListen,
    required this.onLongPress,
    this.enabled = true,
  });

  final RecentFile file;
  final VoidCallback onResume;
  final VoidCallback onListen;
  final VoidCallback onLongPress;

  /// False while another file is opening.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pages = file.pageCount;
    final page = file.lastPage;
    final percent = file.progressPercent;

    return Card.filled(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onResume : null,
        onLongPress: enabled ? onLongPress : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 16,
                children: [
                  RecentThumbnail(
                    fingerprint: file.fingerprint,
                    width: 96,
                    height: 128,
                    radius: 8,
                  ),
                  Expanded(
                    child: SizedBox(
                      height: 128,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.labelContinueReading,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            file.displayName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              height: 1.15,
                            ),
                          ),
                          const Spacer(),
                          if (percent != null) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: file.progress,
                                minHeight: 4,
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],
                          if (pages != null && page != null)
                            Text(
                              percent == null
                                  ? l10n.descPageOfPages(page, pages)
                                  : '${l10n.descPageOfPages(page, pages)}'
                                        ' · ${l10n.descPercentRead(percent)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: enabled ? onResume : null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.menu_book_outlined),
                      label: Text(
                        l10n.actionResume,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: enabled ? onListen : null,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.volume_up_outlined),
                      label: Text(
                        l10n.actionListen,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
