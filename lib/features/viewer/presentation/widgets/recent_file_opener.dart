import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/app/routing/app_router.dart';
import 'package:pdfapp/core/errors/app_exception.dart';
import 'package:pdfapp/core/errors/user_error_message.dart';
import 'package:pdfapp/features/extraction/data/share_service.dart';
import 'package:pdfapp/features/nearby_transfer/domain/send_item.dart';
import 'package:pdfapp/features/viewer/domain/pdf_document_ref.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:pdfapp/features/viewer/presentation/providers.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/recent_thumbnail.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

/// Opening PDFs from Home and from the full recent-files list, in one place:
/// a busy guard, friendly errors, the reopen-failed dialog, and the long-press
/// actions for one recent file.
mixin RecentFileOpener<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// True while a file is being opened. Shown as a progress bar.
  bool busy = false;

  /// Reopens a recent file. If that fails (most often because short "Open
  /// with" access ended when the app closed), offers to find the file again
  /// or remove it, instead of a dead end. With [listen], the reader starts
  /// reading aloud once it is ready.
  Future<void> openRecent(RecentFile recent, {bool listen = false}) async {
    final repo = ref.read(pdfRepositoryProvider);
    final opened = await guardedOpen(
      () => repo.openFromRecent(recent),
      showErrors: false,
      listen: listen,
    );
    if (opened || !mounted) return;

    final choice = await showDialog<_ReopenChoice>(
      context: context,
      builder: (context) => _ReopenFailedDialog(fileName: recent.displayName),
    );
    if (!mounted) return;
    switch (choice) {
      case _ReopenChoice.find:
        await guardedOpen(
          () => repo.relocateRecent(recent),
          onError: (l10n) => l10n.errorReopenFailed,
          listen: listen,
        );
      case _ReopenChoice.remove:
        await ref.read(recentFilesProvider.notifier).remove(recent.fingerprint);
      case null:
        break;
    }
  }

  /// Runs an open action with a busy guard, error handling, navigation, and a
  /// recents refresh. [open] returns null when the user cancelled the picker.
  ///
  /// Returns false only when opening failed. Errors are shown as a snack bar
  /// unless [showErrors] is false (the caller then handles the failure).
  Future<bool> guardedOpen(
    Future<PdfDocumentRef?> Function() open, {
    String Function(AppLocalizations l10n)? onError,
    bool showErrors = true,
    bool listen = false,
  }) async {
    if (busy) return true;
    setState(() => busy = true);
    final l10n = AppLocalizations.of(context);
    try {
      final docRef = await open();
      if (docRef == null || !mounted) return true;
      await ref.read(recentFilesProvider.notifier).refresh();
      if (!mounted) return true;
      await context.pushNamed(
        AppRoute.viewer.name,
        extra: docRef,
        queryParameters: listen ? const {'listen': '1'} : const {},
      );
      // Timestamp, page and thumbnail changed — refresh when we come back.
      if (mounted) await ref.read(recentFilesProvider.notifier).refresh();
      return true;
    } on AppException catch (e) {
      if (mounted && showErrors) {
        final message =
            onError?.call(l10n) ??
            userErrorMessage(l10n, e, fallback: l10n.errorOpenFailed);
        showError(message);
      }
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void showError(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  /// The long-press actions for one recent file: share it with another app,
  /// send it to a nearby phone, or remove it from recents (its thumbnail goes
  /// with it).
  Future<void> showRecentActions(RecentFile file) async {
    final action = await showModalBottomSheet<_RecentAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => _RecentActionsSheet(file: file),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _RecentAction.share:
        await shareRecent(file);
      case _RecentAction.send:
        await context.pushNamed(
          AppRoute.sendFiles.name,
          extra: [SendItem(name: file.displayName, uri: file.uri)],
        );
      case _RecentAction.remove:
        await ref.read(recentFilesProvider.notifier).remove(file.fingerprint);
    }
  }

  /// Shares a recent file with another app, read again from where it is
  /// stored. If it was moved, deleted, or access has ended, a friendly
  /// message is shown instead. The busy bar shows while a large file is
  /// being read.
  Future<void> shareRecent(RecentFile file) async {
    if (busy) return;
    setState(() => busy = true);
    final l10n = AppLocalizations.of(context);
    try {
      await ref
          .read(shareServiceProvider)
          .sharePdf(
            displayName: file.displayName,
            uri: file.uri,
            sheetTitle: l10n.actionShare,
          );
    } on AppException {
      if (mounted) showError(l10n.errorShareFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

enum _ReopenChoice { find, remove }

enum _RecentAction { share, send, remove }

/// Shown when a recent file cannot be reopened. Explains why and offers a way
/// forward, so the recents entry is never a dead button.
class _ReopenFailedDialog extends StatelessWidget {
  const _ReopenFailedDialog({required this.fileName});

  final String fileName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.titleReopenFailed),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(fileName, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 12),
          Text(l10n.helpReopenFailed),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_ReopenChoice.remove),
          child: Text(l10n.labelRemoveFromRecents),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ReopenChoice.find),
          child: Text(l10n.labelFindFileAgain),
        ),
      ],
    );
  }
}

class _RecentActionsSheet extends StatelessWidget {
  const _RecentActionsSheet({required this.file});

  final RecentFile file;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 12),
            child: Row(
              spacing: 16,
              children: [
                RecentThumbnail(
                  fingerprint: file.fingerprint,
                  width: 40,
                  height: 52,
                ),
                Expanded(
                  child: Text(
                    file.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: Text(l10n.actionShare),
            onTap: () => Navigator.of(context).pop(_RecentAction.share),
          ),
          ListTile(
            leading: const Icon(Icons.send_to_mobile_outlined),
            title: Text(l10n.actionSendNearby),
            onTap: () => Navigator.of(context).pop(_RecentAction.send),
          ),
          ListTile(
            leading: const Icon(Icons.close),
            title: Text(l10n.labelRemoveFromRecents),
            onTap: () => Navigator.of(context).pop(_RecentAction.remove),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
