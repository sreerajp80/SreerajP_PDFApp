import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/features/nearby_transfer/presentation/scan_code_screen.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

void main() {
  Future<AppLocalizations> pump(WidgetTester tester, Locale locale) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ScanCodeScreen(),
      ),
    );
    // The test host has no camera, and the camera never starts. After the
    // 30-second start limit the screen must give up and say so (Hard Rule 6:
    // never a silent black box). The spinner animates, so pump frames
    // instead of pumpAndSettle.
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    await tester.pump(const Duration(milliseconds: 100));
    return AppLocalizations.of(tester.element(find.byType(ScanCodeScreen)));
  }

  for (final code in ['en', 'ml']) {
    testWidgets('no camera shows our own localized problem view ($code)', (
      tester,
    ) async {
      final l10n = await pump(tester, Locale(code));
      expect(find.text(l10n.errorCameraUnavailable), findsOneWidget);
      expect(find.text(l10n.labelPermissionsOpenSettings), findsOneWidget);
      expect(find.text(l10n.actionTryAgain), findsOneWidget);
      // None of the package's own (English) error texts.
      expect(
        find.text('Try again'),
        code == 'en' ? findsOneWidget : findsNothing,
      );
      // Clean up: unmount so the screen's timer and controller are disposed.
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
