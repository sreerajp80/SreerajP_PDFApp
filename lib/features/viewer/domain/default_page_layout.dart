import 'package:pdfapp/features/viewer/domain/view_mode.dart';

/// The view mode a file opens in when it has none of its own, from the
/// Reader setting "Default Page Layout" (`auto`, `continuous`,
/// `single_page`). An unknown or missing value means Continuous.
PdfViewMode defaultViewModeFor(String? storedLayout) => switch (storedLayout) {
  'auto' => PdfViewMode.auto,
  'single_page' => PdfViewMode.single,
  _ => PdfViewMode.continuous,
};
