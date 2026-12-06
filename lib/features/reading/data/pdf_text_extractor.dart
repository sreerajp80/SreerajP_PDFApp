import 'package:pdfapp/core/errors/app_exception.dart';
import 'package:pdfapp/features/reading/data/pdf_text_source.dart';
import 'package:pdfrx/pdfrx.dart' as pdfrx;

/// Builds the plain text of a page range, for "Extract text".
///
/// It reads pages through a [PageTextSource], the same text that search,
/// copy and read-aloud use (pdfium, with word spacing repaired by
/// `TextLayoutRepair`). PdfBox is not used here: for many Malayalam fonts it
/// gives control characters instead of letters, while pdfium reads them right.
class PdfTextExtractor {
  const PdfTextExtractor();

  /// Put between two pages, so each page starts on its own paragraph.
  static const String pageSeparator = '\n\n';

  /// pdfium writes a hyphen that breaks a word at the end of a line as the
  /// control character U+0002. In a text file that shows as a broken box.
  static const String _lineEndHyphen = '\u0002';

  /// Other control characters (all but tab, line feed and carriage return)
  /// that would show as boxes in a text file.
  static final RegExp _controlChars = RegExp(
    '[\u0000-\u0008\u000B\u000C\u000E-\u001F]',
  );

  /// Makes pdfium's page text safe for a plain text file: a line-end hyphen
  /// becomes '-' again, other control characters are dropped.
  static String clean(String text) =>
      text.replaceAll(_lineEndHyphen, '-').replaceAll(_controlChars, '');

  /// The text of pages [startPage]..[endPage] (1-based, both included).
  ///
  /// The range is clamped to the document: a start below 1 becomes 1, an end
  /// past the last page (or null) becomes the last page, and an end before the
  /// start reads only the start page. A page with no text adds an empty part,
  /// so the page breaks stay where they are.
  Future<String> extract(
    PageTextSource source, {
    int startPage = 1,
    int? endPage,
  }) async {
    final count = source.pageCount;
    if (count <= 0) return '';

    final first = startPage.clamp(1, count);
    final last = (endPage ?? count).clamp(first, count);

    final parts = <String>[];
    for (var page = first; page <= last; page++) {
      parts.add(clean((await source.page(page)).text).trimRight());
    }
    return parts.join(pageSeparator);
  }
}

/// Reads the text of a PDF file on disk.
///
/// An interface so services can be tested without native pdfium.
abstract interface class PdfFileTextReader {
  /// The text of pages [startPage]..[endPage] of the PDF at [path].
  ///
  /// Throws [PdfPasswordRequiredException] when the PDF is locked and
  /// [password] is missing or wrong, and [PdfCorruptException] when the file
  /// cannot be opened as a PDF.
  Future<String> readText(
    String path, {
    String? password,
    int? startPage,
    int? endPage,
  });
}

/// [PdfFileTextReader] that opens the file with pdfrx (pdfium).
class PdfiumFileTextReader implements PdfFileTextReader {
  const PdfiumFileTextReader({this.extractor = const PdfTextExtractor()});

  final PdfTextExtractor extractor;

  @override
  Future<String> readText(
    String path, {
    String? password,
    int? startPage,
    int? endPage,
  }) async {
    // Give the password once. pdfrx asks again after a wrong one; answering
    // null then makes it stop with a password error instead of looping.
    var given = false;
    String? provide() {
      if (given) return null;
      given = true;
      return password;
    }

    final pdfrx.PdfDocument document;
    try {
      document = await pdfrx.PdfDocument.openFile(
        path,
        passwordProvider: password == null ? null : provide,
      );
    } on pdfrx.PdfPasswordException catch (e) {
      throw PdfPasswordRequiredException(
        'This PDF is locked, so its text cannot be read.',
        cause: e,
      );
    } on pdfrx.PdfException catch (e) {
      throw PdfCorruptException('The PDF could not be opened.', cause: e);
    }

    try {
      return await extractor.extract(
        PdfTextSource(document),
        startPage: startPage ?? 1,
        endPage: endPage,
      );
    } finally {
      await document.dispose();
    }
  }
}
