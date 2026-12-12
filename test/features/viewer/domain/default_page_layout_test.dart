import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/features/viewer/domain/default_page_layout.dart';
import 'package:pdfapp/features/viewer/domain/view_mode.dart';

void main() {
  test('each stored layout maps to its view mode', () {
    expect(defaultViewModeFor('auto'), PdfViewMode.auto);
    expect(defaultViewModeFor('continuous'), PdfViewMode.continuous);
    expect(defaultViewModeFor('single_page'), PdfViewMode.single);
  });

  test('a missing or unknown value means Continuous', () {
    expect(defaultViewModeFor(null), PdfViewMode.continuous);
    expect(defaultViewModeFor('book'), PdfViewMode.continuous);
  });
}
