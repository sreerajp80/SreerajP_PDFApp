import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfapp/features/page_ops/data/page_ops_service.dart';
import 'package:pdfapp/features/printer/data/pdf_builder_service.dart';
import 'package:pdfapp/features/printer/data/print_service.dart';
import 'package:pdfapp/features/printer/data/printer_channel.dart';
import 'package:pdfapp/features/printer/data/web_content_cleaner.dart';
import 'package:pdfapp/features/reading/presentation/providers.dart';
import 'package:pdfapp/features/viewer/presentation/providers.dart';

/// Providers for the Phase 6 printer feature.

final printerChannelProvider = Provider<PrinterChannel>(
  (ref) => PrinterChannel(),
);

final webContentCleanerProvider = Provider<WebContentCleaner>(
  (ref) => const WebContentCleaner(),
);

final pdfBuilderServiceProvider = Provider<PdfBuilderService>(
  (ref) => PdfBuilderService(
    ref.watch(pdfBoxChannelProvider),
    ref.watch(openDocumentChannelProvider),
  ),
);

final printServiceProvider = Provider<PrintService>(
  (ref) => PrintService(
    ref.watch(printerChannelProvider),
    ref.watch(pageOpsServiceProvider),
    ref.watch(pdfBuilderServiceProvider),
  ),
);
