import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/app/routing/app_router.dart';
import 'package:pdfapp/core/platform/open_document_channel.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:pdfapp/features/viewer/presentation/providers.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/continue_reading_card.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/recent_file_opener.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/recent_shelf.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

/// Home, the Library: a "Continue reading" card for the file last read (its
/// first page, how far the reader got, Resume and Listen), a shelf of the
/// other recent files as page covers, a link to the full list, and the Open
/// PDF button (system picker).
///
/// Also the landing point for "Open with" / share intents: the launch intent is
/// consumed once on start, and shared files that arrive while running are
/// handled through the incoming stream. A shared PDF opens in the viewer;
/// shared pictures or text go to the Import screen to become a new PDF
/// (Phase 6).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with RecentFileOpener<HomeScreen> {
  StreamSubscription<IncomingContent>? _incomingSub;

  @override
  void initState() {
    super.initState();
    // After the first frame so navigation/context is ready.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleLaunchIntent();
      _listenForIncoming();
    });
  }

  @override
  void dispose() {
    _incomingSub?.cancel();
    super.dispose();
  }

  Future<void> _handleLaunchIntent() async {
    final repo = ref.read(pdfRepositoryProvider);
    final content = await repo.launchIntent();
    if (content == null || !mounted) return;
    await _handleIncoming(content);
  }

  void _listenForIncoming() {
    final repo = ref.read(pdfRepositoryProvider);
    _incomingSub = repo.incoming.listen((content) {
      if (mounted) _handleIncoming(content);
    });
  }

  /// Sends shared content where it belongs: a PDF to the viewer, pictures or
  /// text to the Import screen that turns them into a new PDF.
  Future<void> _handleIncoming(IncomingContent content) async {
    switch (content) {
      case IncomingPdf(:final document):
        await guardedOpen(
          () => ref.read(pdfRepositoryProvider).openFromIntent(document),
        );
      case IncomingImages():
      case IncomingText():
        await context.pushNamed(AppRoute.import.name, extra: content);
    }
  }

  Future<void> _openWithPicker() async {
    await guardedOpen(() => ref.read(pdfRepositoryProvider).openWithPicker());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final recents = ref.watch(recentFilesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.titleHome),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: l10n.labelOpenSettings,
            onPressed: () => context.pushNamed(AppRoute.settings.name),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: busy ? null : _openWithPicker,
        icon: const Icon(Icons.file_open_outlined),
        label: Text(l10n.labelOpenPdf),
      ),
      body: Column(
        children: [
          if (busy) const LinearProgressIndicator(),
          Expanded(
            child: recents.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => _EmptyRecents(message: l10n.emptyRecentFiles),
              data: (files) => files.isEmpty
                  ? _EmptyRecents(message: l10n.emptyRecentFiles)
                  : _Library(
                      files: files,
                      enabled: !busy,
                      onOpen: openRecent,
                      onListen: (f) => openRecent(f, listen: true),
                      onLongPress: showRecentActions,
                      onSeeAll: () => context.pushNamed(AppRoute.recents.name),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The Library body: the continue card, then the shelf of other files. On a
/// wide screen (landscape, tablet) the card sits beside the shelf.
class _Library extends StatelessWidget {
  const _Library({
    required this.files,
    required this.enabled,
    required this.onOpen,
    required this.onListen,
    required this.onLongPress,
    required this.onSeeAll,
  });

  final List<RecentFile> files;
  final bool enabled;
  final ValueChanged<RecentFile> onOpen;
  final ValueChanged<RecentFile> onListen;
  final ValueChanged<RecentFile> onLongPress;
  final VoidCallback onSeeAll;

  /// How many files the shelf shows; the rest are under "See all".
  static const int shelfLimit = 12;

  /// Width from which the card and the shelf sit side by side.
  static const double wideBreakpoint = 640;

  @override
  Widget build(BuildContext context) {
    // The newest file the reader has a saved page for. A file opened but never
    // given a saved page waits on the shelf.
    RecentFile? current;
    for (final f in files) {
      if (f.lastPage != null) {
        current = f;
        break;
      }
    }
    final continueFile = current;
    final shelfFiles = [
      for (final f in files)
        if (!identical(f, continueFile)) f,
    ].take(shelfLimit).toList();

    final card = continueFile == null
        ? null
        : ContinueReadingCard(
            file: continueFile,
            enabled: enabled,
            onResume: () => onOpen(continueFile),
            onListen: () => onListen(continueFile),
            onLongPress: () => onLongPress(continueFile),
          );
    final shelf = shelfFiles.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ShelfHeader(onSeeAll: onSeeAll),
              RecentShelf(
                files: shelfFiles,
                enabled: enabled,
                onOpen: onOpen,
                onLongPress: onLongPress,
              ),
            ],
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= wideBreakpoint && card != null;
        return ListView(
          // Room at the bottom so the Open PDF button covers nothing.
          padding: const EdgeInsets.only(top: 8, bottom: 96),
          children: [
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 16),
                    child: SizedBox(width: 380, child: card),
                  ),
                  if (shelf != null) Expanded(child: shelf),
                ],
              )
            else ...[
              if (card != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: card,
                ),
              if (card != null && shelf != null) const SizedBox(height: 16),
              ?shelf,
            ],
          ],
        );
      },
    );
  }
}

class _ShelfHeader extends StatelessWidget {
  const _ShelfHeader({required this.onSeeAll});

  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.titleOnYourShelf,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          TextButton(onPressed: onSeeAll, child: Text(l10n.labelSeeAll)),
        ],
      ),
    );
  }
}

class _EmptyRecents extends StatelessWidget {
  const _EmptyRecents({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.picture_as_pdf_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
