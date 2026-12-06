import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/core/platform/open_document_channel.dart';
import 'package:pdfapp/core/platform/pdfbox_channel.dart';
import 'package:pdfapp/core/widgets/screen_snack_bars.dart';
import 'package:pdfapp/features/page_ops/data/page_ops_service.dart';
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

/// A split that fails after a second, longer than the sheet takes to close.
class _FailingSplitService extends PageOpsService {
  _FailingSplitService()
    : super(
        PdfBoxChannel(method: const MethodChannel('fake/pdfbox')),
        OpenDocumentChannel(method: const MethodChannel('fake/open')),
      );

  int splitCalls = 0;

  @override
  Future<void> clearOutputCache() async {}

  @override
  Future<List<String>> split(
    String path, {
    required String displayName,
    String? password,
  }) async {
    splitCalls++;
    await Future<void>.delayed(const Duration(seconds: 1));
    throw Exception('fake failure');
  }
}

/// Stands in for the reader: it owns its messages through [ScreenSnackBars].
class _Host extends StatefulWidget {
  const _Host({this.displayName = 'book.pdf'});

  final String displayName;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with ScreenSnackBars<_Host> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => showPageOpsSheet(
            context,
            path: '/tmp/book.pdf',
            displayName: widget.displayName,
            document: _FakeDocument(19),
            showMessage: showScreenSnackBar,
          ),
          child: const Text('open'),
        ),
      ),
    );
  }
}

void main() {
  Future<void> openSheet(
    WidgetTester tester, {
    Size? size,
    PageOpsService? service,
    String displayName = 'book.pdf',
  }) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (service != null)
            pageOpsServiceProvider.overrideWithValue(service),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: _Host(displayName: displayName),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the copy-on-write promise and the file', (tester) async {
    await openSheet(tester);
    expect(find.text('Page tools'), findsOneWidget);
    expect(find.text('book.pdf'), findsOneWidget);
    expect(find.text(' · 19 pages'), findsOneWidget);
    expect(
      find.text('Your original stays untouched. Every tool saves a new copy.'),
      findsOneWidget,
    );
  });

  testWidgets('a long file name never hides the page count', (tester) async {
    const longName =
        'a_very_long_file_name_that_goes_on_and_on_and_on_and_on_and_on.pdf';
    await openSheet(tester, size: const Size(360, 1400), displayName: longName);
    expect(tester.takeException(), isNull);

    // The name is cut with an ellipsis…
    final name = tester.renderObject<RenderParagraph>(find.text(longName));
    expect(name.didExceedMaxLines, isTrue);

    // …but the count is shown in full, inside the screen.
    final countFinder = find.text(' · 19 pages');
    final count = tester.renderObject<RenderParagraph>(countFinder);
    expect(count.didExceedMaxLines, isFalse);
    expect(tester.getRect(countFinder).right, lessThanOrEqualTo(360));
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

  testWidgets('a failed split closes "Working…" and offers Try again on the '
      'host screen', (tester) async {
    final service = _FailingSplitService();
    await openSheet(tester, size: const Size(420, 1400), service: service);

    await tester.tap(find.text('Split into pages'));
    // Let the sheet close; the split is still running.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Page tools'), findsNothing);
    expect(find.text('Working…'), findsOneWidget);

    // The split fails after a second.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Working…'), findsNothing);
    expect(find.text('Operation failed'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    // Try again works, because it runs on the host, not the closed sheet.
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Working…'), findsOneWidget);
    expect(service.splitCalls, 2);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Working…'), findsNothing);
  });
}
