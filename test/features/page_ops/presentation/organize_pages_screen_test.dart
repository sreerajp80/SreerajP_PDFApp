import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/features/page_ops/presentation/widgets/organize_pages_screen.dart';
import 'package:pdfapp/l10n/app_localizations.dart';
import 'package:pdfrx/pdfrx.dart';

/// A loaded A4 page. Drawing it is never needed here: the test only checks
/// how the thumbnail is turned.
class _FakePage extends Fake implements PdfPage {
  _FakePage(this.pageNumber, this.document);

  @override
  final int pageNumber;

  @override
  final PdfDocument document;

  @override
  bool get isLoaded => true;

  @override
  double get width => 595;

  @override
  double get height => 842;

  @override
  PdfPageRotation get rotation => PdfPageRotation.none;

  /// The thumbnail widget asks for a cancel token and a picture; answer with a
  /// dummy token and "no picture", which it handles by drawing nothing.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #createCancellationToken) return _Token();
    if (invocation.memberName == #render) return Future<PdfImage?>.value();
    return super.noSuchMethod(invocation);
  }
}

class _Token extends Fake implements PdfPageRenderCancellationToken {
  @override
  void cancel() {}
}

class _FakeDocument extends Fake implements PdfDocument {
  _FakeDocument(int count) {
    pages = List.generate(count, (i) => _FakePage(i + 1, this));
  }

  @override
  late final List<PdfPage> pages;

  @override
  Stream<PdfDocumentEvent> get events => const Stream.empty();
}

void main() {
  Widget subject() => ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: OrganizePagesScreen(
        document: _FakeDocument(2),
        path: 'x.pdf',
        displayName: 'x.pdf',
      ),
    ),
  );

  List<int> quarterTurns(WidgetTester tester) => tester
      .widgetList<RotatedBox>(find.byType(RotatedBox))
      .map((box) => box.quarterTurns)
      .toList();

  testWidgets('a rotated page shows a turned thumbnail', (tester) async {
    await tester.pumpWidget(subject());
    await tester.pump();

    expect(quarterTurns(tester), [0, 0]);

    // Rotate the first page once (the first rotate button belongs to page 1).
    await tester.tap(find.byTooltip('Rotate').first);
    await tester.pump();

    expect(quarterTurns(tester), [1, 0]);
  });

  testWidgets('the Undo message goes away when the organizer closes', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => OrganizePagesScreen(
                      document: _FakeDocument(2),
                      path: 'x.pdf',
                      displayName: 'x.pdf',
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // The per-page delete button is in the list view.
    await tester.tap(find.byTooltip('Continuous'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete page').first);
    await tester.pumpAndSettle();
    expect(find.text('Page 1 removed'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    expect(find.text('open'), findsOneWidget);
    expect(find.text('Page 1 removed'), findsNothing);
    expect(find.text('Undo'), findsNothing);
  });

  group('back', () {
    /// Home screen with an "open" button that pushes the organizer, so a back
    /// that leaves the organizer lands on "open" again.
    Widget host() => ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => OrganizePagesScreen(
                    document: _FakeDocument(2),
                    path: 'x.pdf',
                    displayName: 'x.pdf',
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    Future<void> openOrganizer(WidgetTester tester) async {
      await tester.pumpWidget(host());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(OrganizePagesScreen), findsOneWidget);
    }

    Future<void> pressBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    testWidgets('with no edits, back leaves at once', (tester) async {
      await openOrganizer(tester);

      await pressBack(tester);

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(OrganizePagesScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('with pages selected, back only clears the selection', (
      tester,
    ) async {
      await openOrganizer(tester);
      await tester.tap(find.byTooltip('Continuous'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Checkbox>(find.byType(Checkbox).first).value,
        isTrue,
      );

      await pressBack(tester);

      expect(find.byType(OrganizePagesScreen), findsOneWidget);
      expect(
        tester.widget<Checkbox>(find.byType(Checkbox).first).value,
        isFalse,
      );

      // Nothing selected and nothing changed: the next back leaves.
      await pressBack(tester);
      expect(find.byType(OrganizePagesScreen), findsNothing);
    });

    testWidgets('after an edit, back asks first; Keep editing stays', (
      tester,
    ) async {
      await openOrganizer(tester);
      await tester.tap(find.byTooltip('Rotate').first);
      await tester.pump();

      await pressBack(tester);

      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(OrganizePagesScreen), findsOneWidget);
      expect(quarterTurns(tester), [1, 0]);
    });

    testWidgets('after an edit, Discard leaves', (tester) async {
      await openOrganizer(tester);
      await tester.tap(find.byTooltip('Rotate').first);
      await tester.pump();

      await pressBack(tester);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.byType(OrganizePagesScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('an edit that is undone by hand counts as no edit', (
      tester,
    ) async {
      await openOrganizer(tester);
      // Four quarter turns bring the page back to where it started.
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byTooltip('Rotate').first);
        await tester.pump();
      }

      await pressBack(tester);

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(OrganizePagesScreen), findsNothing);
    });
  });
}
