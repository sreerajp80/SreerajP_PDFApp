import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/features/reading/domain/search_hit.dart';
import 'package:pdfapp/features/reading/presentation/widgets/search_match_ruler.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

SearchHit _hit(int page) =>
    SearchHit(pageNumber: page, sourceStart: 0, sourceEnd: 1, rects: const []);

void main() {
  group('pure helpers', () {
    test('pagesWithHits lists each page once, in order', () {
      final state = SearchState(
        query: 'x',
        hits: [_hit(9), _hit(3), _hit(3), _hit(12)],
      );
      expect(SearchMatchRuler.pagesWithHits(state), [3, 9, 12]);
    });

    test('pageAt maps the bar width onto the pages', () {
      expect(SearchMatchRuler.pageAt(0, 100, 19), 1);
      expect(SearchMatchRuler.pageAt(100, 100, 19), 19);
      expect(SearchMatchRuler.pageAt(50, 100, 19), 10);
      // Outside the bar clamps to the ends.
      expect(SearchMatchRuler.pageAt(-20, 100, 19), 1);
      expect(SearchMatchRuler.pageAt(500, 100, 19), 19);
      // A one-page file is always page 1.
      expect(SearchMatchRuler.pageAt(80, 100, 1), 1);
    });

    test('nearestHitPage picks the closest page with a match', () {
      expect(SearchMatchRuler.nearestHitPage([3, 9, 12], 8), 9);
      expect(SearchMatchRuler.nearestHitPage([3, 9, 12], 1), 3);
      // A tie goes to the earlier page.
      expect(SearchMatchRuler.nearestHitPage([4, 8], 6), 4);
      expect(SearchMatchRuler.nearestHitPage([], 6), isNull);
    });
  });

  Future<void> pump(
    WidgetTester tester,
    SearchState state, {
    ValueChanged<int>? onPage,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 340,
              child: SearchMatchRuler(
                state: state,
                pageCount: 19,
                currentPage: 7,
                onPageSelected: onPage ?? (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('draws nothing before anything is typed', (tester) async {
    await pump(tester, const SearchState());
    expect(
      find.descendant(
        of: find.byType(SearchMatchRuler),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
  });

  testWidgets('says how many pages have matches', (tester) async {
    await pump(
      tester,
      SearchState(query: 'x', hits: [_hit(3), _hit(3), _hit(9)]),
    );
    expect(find.bySemanticsLabel('Matches on 2 pages'), findsOneWidget);
  });

  testWidgets('tapping near a tick goes to that page', (tester) async {
    int? chosen;
    await pump(
      tester,
      SearchState(query: 'x', hits: [_hit(3), _hit(18)]),
      onPage: (p) => chosen = p,
    );
    final box = tester.getRect(find.byType(GestureDetector));
    // Tap near the right end: page 18 is the nearest page with a match.
    await tester.tapAt(Offset(box.right - 4, box.center.dy));
    expect(chosen, 18);
  });
}
