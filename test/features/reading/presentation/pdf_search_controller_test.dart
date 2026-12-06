import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pdfapp/features/reading/data/pdf_text_source.dart';
import 'package:pdfapp/features/reading/presentation/pdf_search_controller.dart';

/// A document made of plain strings — no PDF, no pdfium, no device.
class _FakeTextSource implements PageTextSource {
  _FakeTextSource(this.pages);

  final List<String> pages;

  @override
  int get pageCount => pages.length;

  @override
  Future<PageText> page(int pageNumber) async {
    final text = pages[pageNumber - 1];
    return PageText(
      pageNumber: pageNumber,
      text: text,
      charRects: [
        for (var i = 0; i < text.length; i++)
          PdfRect(i * 10, 20, (i * 10) + 10, 10),
      ],
    );
  }
}

/// Runs [query] and waits until every page has been looked at.
Future<void> _searchAll(PdfSearchController search, String query) async {
  final done = Completer<void>();
  void listener() {
    if (search.state.finished && !done.isCompleted) done.complete();
  }

  search.addListener(listener);
  await search.search(query);
  await done.future;
  search.removeListener(listener);
}

void main() {
  // Pages 1, 3 and 4 have matches; page 3 has two. Page 2 has none.
  late PdfSearchController search;

  setUp(() async {
    search = PdfSearchController(
      source: _FakeTextSource(const [
        'apple one',
        'nothing here',
        'apple two apple three',
        'apple four',
      ]),
    );
    await _searchAll(search, 'apple');
  });

  tearDown(() => search.dispose());

  test('the search found the four matches, first one current', () {
    expect(search.state.hits.map((h) => h.pageNumber), [1, 3, 3, 4]);
    expect(search.state.currentIndex, 0);
  });

  test('selectFirstMatchOnPage makes the first match on that page current', () {
    expect(search.selectFirstMatchOnPage(3), isTrue);
    expect(search.state.currentIndex, 1);
    expect(search.state.current!.pageNumber, 3);
  });

  test('next() carries on from the selected match, not from the old one', () {
    search.selectFirstMatchOnPage(4);
    expect(search.state.currentIndex, 3);
    search.next();
    // Wraps to the first match, instead of going to match 2.
    expect(search.state.currentIndex, 0);

    search.selectFirstMatchOnPage(3);
    search.next();
    expect(search.state.currentIndex, 2);
    expect(search.state.current!.pageNumber, 3);
  });

  test('a page with no match returns false and changes nothing', () {
    var notified = 0;
    search.addListener(() => notified++);

    expect(search.selectFirstMatchOnPage(2), isFalse);
    expect(search.state.currentIndex, 0);
    expect(notified, 0);
  });

  test('selecting the current match again does not notify listeners', () {
    var notified = 0;
    search.addListener(() => notified++);

    expect(search.selectFirstMatchOnPage(1), isTrue);
    expect(search.state.currentIndex, 0);
    expect(notified, 0);
  });

  test('selecting a different match notifies listeners once', () {
    var notified = 0;
    search.addListener(() => notified++);

    search.selectFirstMatchOnPage(4);
    expect(notified, 1);
  });
}
