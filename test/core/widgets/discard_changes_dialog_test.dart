import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/core/widgets/discard_changes_dialog.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  /// Opens the dialog and returns a getter for its answer.
  Future<bool? Function()> open(WidgetTester tester) async {
    bool? answer;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                answer = await showDiscardChangesDialog(
                  context,
                  body: l10n.bodyDiscardPageEdits,
                );
              },
              child: const Text('ask'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.titleDiscardChanges), findsOneWidget);
    expect(find.text(l10n.bodyDiscardPageEdits), findsOneWidget);
    return () => answer;
  }

  testWidgets('Discard returns true', (tester) async {
    final answer = await open(tester);
    await tester.tap(find.text(l10n.actionDiscard));
    await tester.pumpAndSettle();
    expect(answer(), isTrue);
  });

  testWidgets('Keep editing returns false', (tester) async {
    final answer = await open(tester);
    await tester.tap(find.text(l10n.actionKeepEditing));
    await tester.pumpAndSettle();
    expect(answer(), isFalse);
  });

  testWidgets('tapping outside keeps the work (false)', (tester) async {
    final answer = await open(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text(l10n.titleDiscardChanges), findsNothing);
    expect(answer(), isFalse);
  });

  testWidgets('back keeps the work (false)', (tester) async {
    final answer = await open(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(l10n.titleDiscardChanges), findsNothing);
    expect(answer(), isFalse);
  });
}
