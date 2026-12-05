import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/app/config/providers.dart';
import 'package:pdfapp/core/errors/app_exception.dart';
import 'package:pdfapp/core/platform/open_document_channel.dart';
import 'package:pdfapp/core/storage/app_database.dart';
import 'package:pdfapp/features/viewer/domain/recent_file.dart';
import 'package:pdfapp/features/viewer/presentation/all_recents_screen.dart';
import 'package:pdfapp/features/viewer/presentation/home_screen.dart';
import 'package:pdfapp/features/viewer/presentation/providers.dart';
import 'package:pdfapp/l10n/app_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/tooltip_checks.dart';

/// A channel that never touches the platform, so Home can be tested off-device.
class _FakeOpenDocumentChannel extends OpenDocumentChannel {
  /// The start-location hint passed to the last picker call, if any.
  String? lastPickInitialUri;
  int pickCount = 0;

  @override
  Future<OpenedDocument?> pickPdf({String? initialUri}) async {
    pickCount++;
    lastPickInitialUri = initialUri;
    return null;
  }

  @override
  Future<IncomingContent?> initialIntent() async => null;

  @override
  Stream<IncomingContent> get incoming => const Stream.empty();

  @override
  Future<OpenedDocument> resolveToCache(String uri) async {
    throw const StorageException('This file could not be reopened.');
  }
}

/// A recents notifier backed by an in-memory list, so the widget test does no
/// real database I/O (real ffi async does not mix with testWidgets' fake clock).
class _FakeRecentFilesNotifier extends RecentFilesNotifier {
  _FakeRecentFilesNotifier(this._files);

  final List<RecentFile> _files;

  @override
  Future<List<RecentFile>> build() async => List.of(_files);

  @override
  Future<void> refresh() async => state = AsyncData(List.of(_files));

  @override
  Future<void> remove(String fingerprint) async {
    _files.removeWhere((f) => f.fingerprint == fingerprint);
    state = AsyncData(List.of(_files));
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDb;

  setUp(() async {
    // Needed only so pdfRepositoryProvider can build its DAOs; never queried.
    appDb = AppDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await appDb.open();
  });

  tearDown(() => appDb.close());

  /// A file opened once but never given a saved page.
  RecentFile recent({int? pageCount}) => RecentFile(
    fingerprint: 'fp1',
    uri: 'content://fp1',
    displayName: 'report.pdf',
    sizeBytes: 100,
    pageCount: pageCount,
    lastOpenedAt: DateTime.fromMillisecondsSinceEpoch(1000),
  );

  /// A file being read: page 5 of 20.
  RecentFile reading() => RecentFile(
    fingerprint: 'fp3',
    uri: 'content://fp3',
    displayName: 'gita.pdf',
    sizeBytes: 300,
    pageCount: 20,
    lastPage: 5,
    lastOpenedAt: DateTime.fromMillisecondsSinceEpoch(2000),
  );

  RecentFile second() => RecentFile(
    fingerprint: 'fp2',
    uri: 'content://fp2',
    displayName: 'notes.pdf',
    sizeBytes: 200,
    lastOpenedAt: DateTime.fromMillisecondsSinceEpoch(500),
  );

  late _FakeOpenDocumentChannel channel;

  Future<void> pumpScreen(
    WidgetTester tester,
    List<RecentFile> files,
    Widget screen,
  ) async {
    channel = _FakeOpenDocumentChannel();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(appDb),
          openDocumentChannelProvider.overrideWithValue(channel),
          recentFilesProvider.overrideWith(
            () => _FakeRecentFilesNotifier(files),
          ),
          // No thumbnails in tests: every cover shows the placeholder.
          recentThumbnailProvider.overrideWith((ref, fingerprint) => null),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expectAllIconButtonsHaveTooltips(tester);
  }

  Future<void> pumpHome(WidgetTester tester, List<RecentFile> files) =>
      pumpScreen(tester, files, const HomeScreen());

  Future<void> pumpAllRecents(WidgetTester tester, List<RecentFile> files) =>
      pumpScreen(tester, files, const AllRecentsScreen());

  group('Home (Library)', () {
    testWidgets('shows the empty state when there are no recents', (
      tester,
    ) async {
      await pumpHome(tester, []);
      expect(
        find.text('No recent files yet. Tap "Open PDF" to read one.'),
        findsOneWidget,
      );
      expect(find.text('Open PDF'), findsOneWidget);
    });

    testWidgets('a file never read sits on the shelf with its page count', (
      tester,
    ) async {
      await pumpHome(tester, [recent(pageCount: 12)]);
      expect(find.text('report.pdf'), findsOneWidget);
      expect(find.text('12 pages'), findsOneWidget);
      expect(find.text('On your shelf'), findsOneWidget);
      expect(find.text('Continue reading'), findsNothing);
    });

    testWidgets('the file being read gets the continue card with progress', (
      tester,
    ) async {
      await pumpHome(tester, [reading()]);
      expect(find.text('Continue reading'), findsOneWidget);
      expect(find.text('gita.pdf'), findsOneWidget);
      expect(find.text('Page 5 of 20 · 25% read'), findsOneWidget);
      expect(find.text('Resume'), findsOneWidget);
      expect(find.text('Listen'), findsOneWidget);
      // Nothing else to show, so no shelf.
      expect(find.text('On your shelf'), findsNothing);
    });

    testWidgets('the continue file is not repeated on the shelf', (
      tester,
    ) async {
      await pumpHome(tester, [reading(), recent(pageCount: 12)]);
      expect(find.text('gita.pdf'), findsOneWidget);
      expect(find.text('report.pdf'), findsOneWidget);
      expect(find.text('On your shelf'), findsOneWidget);
      expect(find.text('See all'), findsOneWidget);
    });

    testWidgets('long-press shows the actions; Remove clears the entry', (
      tester,
    ) async {
      await pumpHome(tester, [recent()]);
      await tester.longPress(find.text('report.pdf'));
      await tester.pumpAndSettle();
      expect(find.text('Send to nearby phone'), findsOneWidget);

      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('report.pdf'), findsNothing);
    });

    Future<void> tapFailingRecent(WidgetTester tester) async {
      await pumpHome(tester, [recent()]);
      await tester.tap(find.text('report.pdf'));
      await tester.pumpAndSettle();
    }

    testWidgets('a recent file that fails to open shows the recovery dialog', (
      tester,
    ) async {
      await tapFailingRecent(tester);

      expect(find.text("Can't reopen file"), findsOneWidget);
      expect(find.text('Find file'), findsOneWidget);
      // The file name appears on the shelf and in the dialog.
      expect(find.text('report.pdf'), findsNWidgets(2));
    });

    testWidgets('"Find file" opens the picker near the old file', (
      tester,
    ) async {
      await tapFailingRecent(tester);

      await tester.tap(find.text('Find file'));
      await tester.pumpAndSettle();

      expect(find.text("Can't reopen file"), findsNothing);
      expect(channel.pickCount, 1);
      expect(channel.lastPickInitialUri, 'content://fp1');
    });

    testWidgets('"Remove" in the dialog clears the recent entry', (
      tester,
    ) async {
      await tapFailingRecent(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Remove'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('report.pdf'), findsNothing);
    });

    testWidgets('"Cancel" closes the dialog and keeps the entry', (
      tester,
    ) async {
      await tapFailingRecent(tester);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text("Can't reopen file"), findsNothing);
      expect(find.text('report.pdf'), findsOneWidget);
      expect(channel.pickCount, 0);
    });

    testWidgets('Listen on a file that cannot reopen also offers recovery', (
      tester,
    ) async {
      await pumpHome(tester, [reading()]);
      await tester.tap(find.text('Listen'));
      await tester.pumpAndSettle();
      expect(find.text("Can't reopen file"), findsOneWidget);
    });

    testWidgets('a wide screen puts the card beside the shelf', (tester) async {
      tester.view.physicalSize = const Size(1000, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpHome(tester, [reading(), recent(pageCount: 12)]);
      final card = tester.getTopLeft(find.text('Continue reading'));
      final shelf = tester.getTopLeft(find.text('On your shelf'));
      // The shelf starts to the right of the 380-wide card, on the same row.
      expect(shelf.dx, greaterThan(card.dx + 200));
      expect(shelf.dy, lessThan(card.dy + 100));
    });
  });

  group('See all (every recent file)', () {
    testWidgets('lists each file with its details', (tester) async {
      await pumpAllRecents(tester, [reading(), recent(pageCount: 12)]);
      expect(find.text('Recent files'), findsOneWidget);
      expect(find.text('20 pages · 25% read'), findsOneWidget);
      expect(find.text('12 pages'), findsOneWidget);
    });

    testWidgets('the remove button clears a recent entry', (tester) async {
      await pumpAllRecents(tester, [recent()]);
      await tester.tap(find.byTooltip('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('report.pdf'), findsNothing);
    });

    testWidgets(
      'long-press starts selection; taps add files; close clears it',
      (tester) async {
        await pumpAllRecents(tester, [recent(), second()]);

        await tester.longPress(find.text('report.pdf'));
        await tester.pumpAndSettle();
        expect(find.text('1 selected'), findsOneWidget);
        expect(find.byTooltip('Send to nearby phone'), findsOneWidget);
        // While selecting: no remove buttons.
        expect(find.byTooltip('Remove'), findsNothing);
        expectAllIconButtonsHaveTooltips(tester);

        // A tap now selects instead of opening.
        await tester.tap(find.text('notes.pdf'));
        await tester.pumpAndSettle();
        expect(find.text('2 selected'), findsOneWidget);
        expect(find.text("Can't reopen file"), findsNothing);

        await tester.tap(find.byTooltip('Cancel selection'));
        await tester.pumpAndSettle();
        expect(find.text('2 selected'), findsNothing);
        expect(find.text('Recent files'), findsOneWidget);
      },
    );

    testWidgets('tapping the only selected file ends selection', (
      tester,
    ) async {
      await pumpAllRecents(tester, [recent()]);
      await tester.longPress(find.text('report.pdf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('report.pdf'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsNothing);
    });

    testWidgets('a failing file shows the recovery dialog here too', (
      tester,
    ) async {
      await pumpAllRecents(tester, [recent()]);
      await tester.tap(find.text('report.pdf'));
      await tester.pumpAndSettle();
      expect(find.text("Can't reopen file"), findsOneWidget);
    });
  });
}
