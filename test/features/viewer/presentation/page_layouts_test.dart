import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pdfapp/features/viewer/domain/view_mode.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/page_layouts.dart';

void main() {
  group('Page Layouts & View Mode', () {
    test('PdfViewMode storage serialization and fallback', () {
      expect(PdfViewMode.fromStorage('auto'), PdfViewMode.auto);
      expect(PdfViewMode.fromStorage('continuous'), PdfViewMode.continuous);
      expect(PdfViewMode.fromStorage('single'), PdfViewMode.single);
      expect(PdfViewMode.fromStorage('book'), PdfViewMode.book);
      expect(PdfViewMode.fromStorage('invalid'), PdfViewMode.auto);
    });

    test('auto is a vertical stack on phones', () {
      final layout = layoutFor(PdfViewMode.auto);
      expect(layout, isA<SequentialPagesLayout>());
      expect((layout as SequentialPagesLayout).scrollDirection, Axis.vertical);
    });

    test('auto is book spreads on wide screens and foldables', () {
      final layout = layoutFor(PdfViewMode.auto, isWideOrFoldable: true);
      expect(layout, isA<FacingPagesLayout>());
    });

    test('continuous is a vertical stack', () {
      final layout = layoutFor(PdfViewMode.continuous);
      expect(layout, isA<SequentialPagesLayout>());
      expect((layout as SequentialPagesLayout).scrollDirection, Axis.vertical);
      expect(layout.margin, kPageMargin);
    });

    test('single is one horizontal row', () {
      final layout = layoutFor(PdfViewMode.single);
      expect(layout, isA<SequentialPagesLayout>());
      expect(
        (layout as SequentialPagesLayout).scrollDirection,
        Axis.horizontal,
      );
    });

    test('book pairs pages 1-2 (no cover page) with the normal margin', () {
      final layout = layoutFor(PdfViewMode.book) as FacingPagesLayout;
      expect(layout.coverPage, isFalse);
      expect(layout.rightToLeft, isFalse);
      expect(layout.margin, kPageMargin);
    });

    test('book adds half the hinge width to the margin', () {
      final layout =
          layoutFor(PdfViewMode.book, hingeGap: 20) as FacingPagesLayout;
      expect(layout.margin, kPageMargin + 10);
    });
  });
}
