import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/core/errors/user_error_message.dart';
import 'package:pdfapp/core/logging/app_logger.dart';
import 'package:pdfapp/features/page_ops/data/page_ops_service.dart';
import 'package:pdfapp/features/page_ops/presentation/widgets/batch_operations_dialog.dart';
import 'package:pdfapp/features/page_ops/presentation/widgets/booklet_dialog.dart';
import 'package:pdfapp/features/page_ops/presentation/widgets/organize_pages_screen.dart';
import 'package:pdfapp/features/page_ops/presentation/widgets/page_ops_result_dialog.dart';
import 'package:pdfapp/features/page_ops/presentation/widgets/protect_dialog.dart';
import 'package:pdfapp/features/page_ops/presentation/widgets/smart_trim_dialog.dart';
import 'package:pdfapp/features/page_ops/presentation/widgets/unlock_dialog.dart';
import 'package:pdfapp/features/page_ops/presentation/widgets/watermark_dialog.dart';
import 'package:pdfapp/features/printer/presentation/widgets/n_up_dialog.dart';
import 'package:pdfapp/l10n/app_localizations.dart';
import 'package:pdfrx/pdfrx.dart';

/// Opens the Phase 4 & Phase 11 "Page tools" bottom sheet for the open document.
///
/// [context] is the calling screen's. Split, Compress and Merge close the
/// sheet before they run, so they show their progress, result and errors on
/// this screen instead of on the closed sheet. [showMessage] shows a message
/// that belongs to the calling screen (pass `ScreenSnackBars.showScreenSnackBar`),
/// so a "Try again" message goes away when that screen closes.
Future<void> showPageOpsSheet(
  BuildContext context, {
  required String path,
  required String displayName,
  required PdfDocument document,
  required ValueChanged<SnackBar> showMessage,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PageOpsSheet(
      hostContext: context,
      showMessage: showMessage,
      path: path,
      displayName: displayName,
      document: document,
    ),
  );
}

class _PageOpsSheet extends ConsumerWidget {
  const _PageOpsSheet({
    required this.hostContext,
    required this.showMessage,
    required this.path,
    required this.displayName,
    required this.document,
  });

  /// The screen that opened the sheet. It outlives the sheet.
  final BuildContext hostContext;

  /// Shows a message owned by [hostContext]'s screen.
  final ValueChanged<SnackBar> showMessage;

  final String path;

  /// The original document's name, used to name every new file.
  final String displayName;
  final PdfDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pageCount = document.pages.length;
    final subtitleStyle = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    void openDialog(Widget dialog) {
      Navigator.of(context).pop();
      showDialog<void>(context: context, builder: (_) => dialog);
    }

    final groups = <(String, List<_Tool>)>[
      (
        l10n.labelGroupArrange,
        [
          _Tool(
            icon: Icons.reorder,
            label: l10n.actionOrganize,
            hint: l10n.descOrganize,
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => OrganizePagesScreen(
                    document: document,
                    path: path,
                    displayName: displayName,
                  ),
                ),
              );
            },
          ),
          _Tool(
            icon: Icons.call_split,
            label: l10n.actionSplit,
            hint: l10n.descSplit,
            onTap: () => _split(context, ref),
          ),
          _Tool(
            icon: Icons.dynamic_feed,
            label: l10n.titleBatchOperations,
            hint: l10n.descBatchOperations,
            onTap: () => openDialog(const BatchOperationsDialog()),
          ),
        ],
      ),
      (
        l10n.labelGroupCombine,
        [
          _Tool(
            icon: Icons.merge_type,
            label: l10n.actionMerge,
            hint: l10n.descMerge,
            onTap: () => _merge(context, ref),
          ),
          _Tool(
            icon: Icons.compress,
            label: l10n.actionCompress,
            hint: l10n.descCompress,
            onTap: () => _compress(context, ref),
          ),
          _Tool(
            icon: Icons.grid_4x4,
            label: l10n.actionNUp,
            hint: l10n.descNUp,
            onTap: () => openDialog(
              NUpDialog(path: path, jobName: displayName, pageCount: pageCount),
            ),
          ),
          _Tool(
            icon: Icons.menu_book,
            label: l10n.actionBooklet,
            hint: l10n.descBooklet,
            onTap: () => openDialog(
              BookletDialog(
                path: path,
                displayName: displayName,
                pageCount: pageCount,
              ),
            ),
          ),
        ],
      ),
      (
        l10n.labelGroupProtect,
        [
          _Tool(
            icon: Icons.lock_outline,
            label: l10n.actionProtect,
            hint: l10n.descProtect,
            onTap: () =>
                openDialog(ProtectDialog(path: path, displayName: displayName)),
          ),
          _Tool(
            icon: Icons.lock_open,
            label: l10n.actionRemovePassword,
            hint: l10n.descUnlock,
            onTap: () =>
                openDialog(UnlockDialog(path: path, displayName: displayName)),
          ),
          _Tool(
            icon: Icons.branding_watermark,
            label: l10n.actionWatermark,
            hint: l10n.descWatermark,
            onTap: () => openDialog(
              WatermarkDialog(
                path: path,
                displayName: displayName,
                pageCount: pageCount,
              ),
            ),
          ),
          _Tool(
            icon: Icons.crop,
            label: l10n.actionTrimMargins,
            hint: l10n.descTrimMargins,
            onTap: () => openDialog(
              SmartTrimDialog(path: path, displayName: displayName),
            ),
          ),
        ],
      ),
    ];

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.titlePageTools, style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            // Only the name shrinks, so a long name never hides the count.
            Row(
              children: [
                Flexible(
                  child: Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: subtitleStyle,
                  ),
                ),
                Text(
                  ' · ${l10n.descPageCount(pageCount)}',
                  maxLines: 1,
                  style: subtitleStyle,
                ),
              ],
            ),
            const SizedBox(height: 16),
            // The promise every tool here keeps (copy-on-write).
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    Icon(Icons.file_copy_outlined, color: scheme.primary),
                    Expanded(
                      child: Text(
                        l10n.descOriginalUntouched,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final (title, tools) in groups) ...[
              const SizedBox(height: 20),
              Text(
                title,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              _ToolGrid(tools: tools),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _merge(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final service = ref.read(pageOpsServiceProvider);
    final picked = await service.pickPdfsToMerge();
    if (picked.isEmpty) return;
    if (!context.mounted) return;
    Navigator.of(context).pop(); // close the sheet

    // The open document goes first, then the picked files in the order chosen.
    final paths = [path, ...picked.map((d) => d.cachePath)];
    await _runWithProgress(
      hostContext,
      service,
      title: l10n.titleMergeDone,
      run: () async => [await service.merge(paths, displayName: displayName)],
    );
  }

  Future<void> _split(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final service = ref.read(pageOpsServiceProvider);
    Navigator.of(context).pop(); // close the sheet
    await _runWithProgress(
      hostContext,
      service,
      title: l10n.titleSplitDone,
      run: () => service.split(path, displayName: displayName),
    );
  }

  Future<void> _compress(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final service = ref.read(pageOpsServiceProvider);
    Navigator.of(context).pop(); // close the sheet
    await _runWithProgress(
      hostContext,
      service,
      title: l10n.titleCompressDone,
      note: l10n.descCompressBestEffortNote,
      run: () async => [await service.compress(path, displayName: displayName)],
    );
  }

  /// Runs [run] behind a blocking progress dialog, then shows the result.
  ///
  /// [context] must be the host screen's, never the sheet's: the sheet is
  /// already closed, and its context goes away while [run] is still working.
  Future<void> _runWithProgress(
    BuildContext context,
    PageOpsService service, {
    required String title,
    String? note,
    required Future<List<String>> Function() run,
  }) async {
    final l10n = AppLocalizations.of(context);
    await service.clearOutputCache();
    if (!context.mounted) return;

    // showDialog uses the root navigator, so the progress dialog is closed
    // on the root navigator too.
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(l10n.labelWorkingProgress),
          ],
        ),
      ),
    );

    try {
      final outputs = await run();
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close progress
      if (outputs.isEmpty) {
        showMessage(SnackBar(content: Text(l10n.errorOpFailed)));
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (_) =>
            PageOpsResultDialog(title: title, outputPaths: outputs, note: note),
      );
    } catch (e, st) {
      AppLogger.error(
        'page_ops_sheet: operation failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close progress
      // Owned by the host screen, so it is removed when that screen closes.
      showMessage(
        SnackBar(
          content: Text(
            userErrorMessage(l10n, e, fallback: l10n.errorOpFailed),
          ),
          action: SnackBarAction(
            label: l10n.actionTryAgain,
            onPressed: () {
              if (!context.mounted) return;
              _runWithProgress(
                context,
                service,
                title: title,
                note: note,
                run: run,
              );
            },
          ),
        ),
      );
    }
  }
}

/// One tool in the grid: its icon, short label, longer hint, and action.
class _Tool {
  const _Tool({
    required this.icon,
    required this.label,
    required this.hint,
    required this.onTap,
  });

  final IconData icon;
  final String label;

  /// The tool's longer description, shown as a tooltip and read by screen
  /// readers, so nothing the old list showed is lost.
  final String hint;
  final VoidCallback onTap;
}

/// Tools laid out four to a row (more on wide screens). A label may wrap to
/// two lines, which Malayalam and Sanskrit labels often need.
class _ToolGrid extends StatelessWidget {
  const _ToolGrid({required this.tools});

  final List<_Tool> tools;

  static const double gap = 8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / 110).floor().clamp(4, 8);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: 12,
          children: [
            for (final tool in tools)
              SizedBox(
                width: width,
                child: _ToolTile(tool: tool),
              ),
          ],
        );
      },
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.tool});

  final _Tool tool;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Tooltip(
      message: tool.hint,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        hint: tool.hint,
        child: InkWell(
          onTap: tool.onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              spacing: 6,
              children: [
                Container(
                  width: 58,
                  height: 52,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(tool.icon, color: scheme.onSurface),
                ),
                Text(
                  tool.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
