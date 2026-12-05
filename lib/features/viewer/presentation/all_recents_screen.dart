import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/app/routing/app_router.dart';
import 'package:pdfapp/features/nearby_transfer/domain/send_item.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:pdfapp/features/viewer/presentation/providers.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/recent_file_opener.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/recent_shelf.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/recent_thumbnail.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

/// Every recent file, as a list with its first page, page count and progress
/// ("See all" on Home). Tap opens a file; the ✕ removes it. A long-press starts
/// selection, to send several files to a nearby phone at once.
class AllRecentsScreen extends ConsumerStatefulWidget {
  const AllRecentsScreen({super.key});

  @override
  ConsumerState<AllRecentsScreen> createState() => _AllRecentsScreenState();
}

class _AllRecentsScreenState extends ConsumerState<AllRecentsScreen>
    with RecentFileOpener<AllRecentsScreen> {
  /// Recent files picked for sending (by fingerprint). Not empty means the
  /// screen is in selection mode: a long-press starts it, taps add or remove.
  final Set<String> _selected = {};

  void _toggleSelected(RecentFile file) {
    setState(() {
      if (!_selected.remove(file.fingerprint)) _selected.add(file.fingerprint);
    });
  }

  void _clearSelection() => setState(_selected.clear);

  /// Opens the Send screen with the selected recent files.
  void _sendSelected(List<RecentFile> files) {
    final items = [
      for (final f in files)
        if (_selected.contains(f.fingerprint))
          SendItem(name: f.displayName, uri: f.uri),
    ];
    _clearSelection();
    if (items.isEmpty) return;
    context.pushNamed(AppRoute.sendFiles.name, extra: items);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final recents = ref.watch(recentFilesProvider);
    final selecting = _selected.isNotEmpty;

    return PopScope(
      // Back first leaves selection mode, then leaves the screen as usual.
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selecting) _clearSelection();
      },
      child: Scaffold(
        appBar: selecting
            ? AppBar(
                leading: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: l10n.tooltipCancelSelection,
                  onPressed: _clearSelection,
                ),
                title: Text(l10n.labelSelectedCount(_selected.length)),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.send_to_mobile_outlined),
                    tooltip: l10n.actionSendNearby,
                    onPressed: () =>
                        _sendSelected(recents.value ?? const <RecentFile>[]),
                  ),
                ],
              )
            : AppBar(title: Text(l10n.titleRecentFiles)),
        body: Column(
          children: [
            if (busy) const LinearProgressIndicator(),
            Expanded(
              child: recents.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => Center(child: Text(l10n.emptyRecentFiles)),
                data: (files) => files.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            l10n.emptyRecentFiles,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : _RecentsList(
                        files: files,
                        selected: _selected,
                        onOpen: (f) =>
                            selecting ? _toggleSelected(f) : openRecent(f),
                        onLongPress: _toggleSelected,
                        onRemove: (f) => ref
                            .read(recentFilesProvider.notifier)
                            .remove(f.fingerprint),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentsList extends StatelessWidget {
  const _RecentsList({
    required this.files,
    required this.selected,
    required this.onOpen,
    required this.onLongPress,
    required this.onRemove,
  });

  /// Every row looks the same: whether a file can still be opened is found
  /// out only when it is tapped (the reopen dialog then offers a way out).
  /// A start-up check was tried and removed — it could not tell a deleted
  /// file from lost permission, and showed short-term links as fine.
  final List<RecentFile> files;

  /// Fingerprints of the selected files. Not empty means selection mode.
  final Set<String> selected;
  final ValueChanged<RecentFile> onOpen;
  final ValueChanged<RecentFile> onLongPress;
  final ValueChanged<RecentFile> onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: files.length,
      itemBuilder: (context, index) {
        final file = files[index];
        final details = recentFileDetails(l10n, file);
        final isSelected = selected.contains(file.fingerprint);
        return ListTile(
          selected: isSelected,
          leading: selected.isNotEmpty
              ? SizedBox(
                  width: 40,
                  child: Icon(
                    isSelected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                  ),
                )
              : RecentThumbnail(
                  fingerprint: file.fingerprint,
                  width: 40,
                  height: 52,
                  radius: 6,
                ),
          title: Text(file.displayName, overflow: TextOverflow.ellipsis),
          subtitle: details == null ? null : Text(details),
          trailing: selected.isEmpty
              ? IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: l10n.labelRemoveFromRecents,
                  onPressed: () => onRemove(file),
                )
              : null,
          onTap: () => onOpen(file),
          onLongPress: () => onLongPress(file),
        );
      },
    );
  }
}
