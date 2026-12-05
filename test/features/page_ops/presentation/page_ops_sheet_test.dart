import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/features/page_ops/presentation/page_ops_sheet.dart';
import 'package:pdfapp/l10n/app_localizations.dart';
import 'package:pdfrx/pdfrx.dart';

/// The sheet only needs the page count, so no real PDF engine is loaded.
class _FakePage extends Fake implements PdfPage {}

class _FakeDocument extends Fake implements PdfDocument {
  _FakeDocument(int pageCount)
    : _pages = List.generate(pageCount, (_) => _FakePage());

  final List<PdfPage> _pages;

  @override
  List<PdfPage> get pages => _pages;
}

void main() {
  Future<void> openSheet(WidgetTester tester, {Size? size}) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showPageOpsSheet(
                    context,
                    path: '/tmp/book.pdf',
                    displayName: 'book.pdf',
                    document: _FakeDocument(19),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the copy-on-write promise and the file', (tester) async {
    await openSheet(tester);
    expect(find.text('Page tools'), findsOneWidget);
    expect(find.text('book.pdf · 19 pages'), findsOneWidget);
    expect(
      find.text('Your original stays untouched. Every tool saves a new copy.'),
      findsOneWidget,
    );
  });

  testWidgets('groups all 11 tools under 3 headings', (tester) async {
    await openSheet(tester, size: const Size(420, 1400));
    for (final heading in [
      'Arrange pages',
      'Combine & shrink',
      'Protect & mark',
    ]) {
      expect(find.text(heading), findsOneWidget);
    }
    // Every tool keeps its longer description as a tooltip.
    final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip));
    expect(tooltips.length, greaterThanOrEqualTo(11));
    expect(tooltips.every((t) => (t.message ?? '').trim().isNotEmpty), isTrue);
  });

  testWidgets('tools sit four to a row on a phone', (tester) async {
    await openSheet(tester, size: const Size(400, 1400));
    final first = tester.getTopLeft(find.text('Merge PDFs'));
    final fourth = tester.getTopLeft(find.text('Create booklet'));
    expect(fourth.dy, closeTo(first.dy, 1));
    expect(fourth.dx, greaterThan(first.dx));
  });
}
