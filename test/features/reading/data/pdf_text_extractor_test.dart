import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/features/reading/data/pdf_text_extractor.dart';
import 'package:pdfapp/features/reading/data/pdf_text_source.dart';

/// Pages of plain text, and a record of which pages were read.
class _FakeSource implements PageTextSource {
  _FakeSource(this.pages);

  final List<String> pages;
  final read = <int>[];

  @override
  int get pageCount => pages.length;

  @override
  Future<PageText> page(int pageNumber) async {
    read.add(pageNumber);
    return PageText(
      pageNumber: pageNumber,
      text: pages[pageNumber - 1],
      charRects: const [],
    );
  }
}

void main() {
  const extractor = PdfTextExtractor();

  test('joins every page in order with a blank line between', () async {
    final source = _FakeSource(['one', 'two', 'three']);

    final text = await extractor.extract(source);

    expect(text, 'one\n\ntwo\n\nthree');
    expect(source.read, [1, 2, 3]);
  });

  test('reads only the asked range', () async {
    final source = _FakeSource(['one', 'two', 'three', 'four']);

    final text = await extractor.extract(source, startPage: 2, endPage: 3);

    expect(text, 'two\n\nthree');
    expect(source.read, [2, 3]);
  });

  test('clamps a range that goes past the document', () async {
    final source = _FakeSource(['one', 'two']);

    expect(
      await extractor.extract(source, startPage: 0, endPage: 9),
      'one\n\ntwo',
    );
    expect(await extractor.extract(source, startPage: 5), 'two');
    expect(await extractor.extract(source, startPage: 2, endPage: 1), 'two');
  });

  test('keeps an empty page so page breaks stay in place', () async {
    final source = _FakeSource(['one', '   \n', 'three']);

    expect(await extractor.extract(source), 'one\n\n\n\nthree');
  });

  test('an empty document gives empty text', () async {
    expect(await extractor.extract(_FakeSource([])), '');
  });

  test('keeps Malayalam text exactly as the page gives it', () async {
    final source = _FakeSource([
      'മൂല ശ്ലോകം  \n',
      'ധർമ്മക്ഷേത്രേ കുരുക്ഷേത്രേ',
    ]);

    final text = await extractor.extract(source);

    expect(text, 'മൂല ശ്ലോകം\n\nധർമ്മക്ഷേത്രേ കുരുക്ഷേത്രേ');
    // No control characters (the PdfBox bug this replaces).
    expect(RegExp(r'[\x00-\x08\x0B-\x1F]').hasMatch(text), isFalse);
  });

  test("a line-end hyphen from pdfium becomes '-' again", () async {
    // Seen on the Malayalam Gita PDF: "ആകുല-ഈക്ഷണം" broken over two lines.
    final source = _FakeSource(['പൂർണ്ണ-ആകുല\u0002ഈക്ഷണം']);

    expect(await extractor.extract(source), 'പൂർണ്ണ-ആകുല-ഈക്ഷണം');
  });

  test('other control characters are dropped; tabs and lines stay', () {
    expect(
      PdfTextExtractor.clean('a\u0000b\u001Fc\td\ne\r\nf'),
      'abc\td\ne\r\nf',
    );
  });
}
