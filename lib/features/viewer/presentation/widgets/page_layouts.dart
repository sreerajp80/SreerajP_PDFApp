import 'package:flutter/widgets.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pdfapp/features/viewer/domain/view_mode.dart';

/// Margin around and between pages, in document units. Equal to pdfrx's
/// default margin and spacing, so the sequential layouts use their defaults.
const double kPageMargin = 8.0;

/// Builds the `pdfrx` page-layout strategy for a [PdfViewMode].
///
/// - [PdfViewMode.auto] selects dual-page book spreads on wide screens/foldables and
///   the vertical continuous stack on phones.
/// - [PdfViewMode.continuous] is the vertical stack (lazy, good for normal reading).
/// - [PdfViewMode.single] lays pages left-to-right in one row, so the viewer
///   scrolls horizontally one page at a time (also used as the large-file
///   degraded mode).
/// - [PdfViewMode.book] stacks pages two-across in vertical spreads, pairing
///   pages 1–2, 3–4 … (no separate cover page). On a foldable, half the hinge
///   width is added to the margin so no page falls under the hinge.
PdfPageLayoutStrategy layoutFor(
  PdfViewMode mode, {
  bool isWideOrFoldable = false,
  double hingeGap = 0,
}) => switch (mode) {
  PdfViewMode.auto => isWideOrFoldable ? _bookSpreads(hingeGap) : _continuous,
  PdfViewMode.continuous => _continuous,
  PdfViewMode.single => const SequentialPagesLayout(
    scrollDirection: Axis.horizontal,
  ),
  PdfViewMode.book => _bookSpreads(hingeGap),
};

const _continuous = SequentialPagesLayout();

FacingPagesLayout _bookSpreads(double hingeGap) => FacingPagesLayout(
  margin: kPageMargin + (hingeGap > 0 ? hingeGap / 2 : 0),
  coverPage: false,
);
