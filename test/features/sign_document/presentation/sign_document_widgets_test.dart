import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/features/sign_document/domain/saved_signature.dart';
import 'package:pdfapp/features/sign_document/presentation/my_signatures_sheet.dart';
import 'package:pdfapp/features/sign_document/presentation/providers.dart';
import 'package:pdfapp/features/sign_document/presentation/signature_pad_screen.dart';
import 'package:pdfapp/l10n/app_localizations.dart';
import 'package:pdfapp/l10n/sa_material_localizations.dart';

import '../../../helpers/tooltip_checks.dart';

// A valid 1 x 1 see-through PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

LoadedSignature _loaded(int id) => LoadedSignature(
  signature: SavedSignature(
    id: id,
    fileName: 'sig_$id.png',
    widthPx: 1,
    heightPx: 1,
    source: SignatureSource.drawn,
    createdAt: DateTime(2026),
  ),
  png: _png,
);

class _FakeSignatures extends MySignaturesNotifier {
  _FakeSignatures(this.items);

  final List<LoadedSignature> items;

  @override
  Future<List<LoadedSignature>> build() async => items;
}

Widget _app(
  Locale locale,
  Widget home, {
  List<LoadedSignature> items = const [],
}) {
  return ProviderScope(
    overrides: [
      mySignaturesProvider.overrideWith(() => _FakeSignatures(items)),
    ],
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        SaMaterialLocalizationsDelegate(),
        SaCupertinoLocalizationsDelegate(),
        SaWidgetsLocalizationsDelegate(),
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> phoneSize(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  for (final code in ['en', 'ml', 'sa']) {
    final locale = Locale(code);
    final l10n = lookupAppLocalizations(locale);

    testWidgets('My signatures sheet lists saved signatures ($code)', (
      tester,
    ) async {
      await phoneSize(tester);
      SignFlowChoice? picked;
      await tester.pumpWidget(
        _app(
          locale,
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    picked = await showModalBottomSheet<SignFlowChoice>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const MySignaturesSheet(),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          items: [_loaded(1), _loaded(2)],
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text(l10n.titleMySignatures), findsOneWidget);
      expect(find.text(l10n.descSignNotDigital), findsOneWidget);
      expect(find.text(l10n.actionDrawSignature), findsOneWidget);
      expect(find.text(l10n.actionImportSignature), findsOneWidget);
      expect(find.byTooltip(l10n.tooltipDeleteSignature), findsNWidgets(2));
      expectAllIconButtonsHaveTooltips(tester);

      await tester.tap(find.bySemanticsLabel(l10n.descSavedSignature).first);
      await tester.pumpAndSettle();
      expect(picked, isA<UseSavedSignature>());
      expect((picked! as UseSavedSignature).signature.signature.id, 1);
    });

    testWidgets('My signatures sheet shows the empty text ($code)', (
      tester,
    ) async {
      await phoneSize(tester);
      await tester.pumpWidget(
        _app(locale, const Scaffold(body: MySignaturesSheet())),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.emptyMySignatures), findsOneWidget);
    });

    testWidgets('Signature pad enables Save only after drawing ($code)', (
      tester,
    ) async {
      await phoneSize(tester);
      await tester.pumpWidget(_app(locale, const SignaturePadScreen()));
      await tester.pumpAndSettle();

      FilledButton save() => tester.widget<FilledButton>(
        find.ancestor(
          of: find.text(l10n.actionSave),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );

      expect(find.text(l10n.titleDrawSignature), findsOneWidget);
      expect(find.text(l10n.labelPenThin), findsOneWidget);
      expect(save().onPressed, isNull);
      expectAllIconButtonsHaveTooltips(tester);

      // Draw one stroke across the pad.
      final pad = find.bySemanticsLabel(l10n.descSignHere);
      final centre = tester.getCenter(pad);
      await tester.dragFrom(centre, const Offset(80, 10));
      await tester.pump();
      expect(save().onPressed, isNotNull);

      await tester.tap(find.byTooltip(l10n.actionUndo));
      await tester.pump();
      expect(save().onPressed, isNull);
    });
  }

  group('Signature pad back', () {
    final l10n = lookupAppLocalizations(const Locale('en'));

    /// A screen with an "open" button that pushes the pad, so leaving the pad
    /// shows "open" again.
    Widget host({EdgeInsets gestureInsets = EdgeInsets.zero}) => _app(
      const Locale('en'),
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(systemGestureInsets: gestureInsets),
                  child: const SignaturePadScreen(),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );

    Future<void> openPad(
      WidgetTester tester, {
      EdgeInsets gestureInsets = EdgeInsets.zero,
    }) async {
      await phoneSize(tester);
      await tester.pumpWidget(host(gestureInsets: gestureInsets));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(SignaturePadScreen), findsOneWidget);
    }

    Future<void> draw(WidgetTester tester) async {
      final centre = tester.getCenter(find.bySemanticsLabel(l10n.descSignHere));
      await tester.dragFrom(centre, const Offset(80, 10));
      await tester.pump();
    }

    Future<void> pressBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    testWidgets('with nothing drawn, back leaves at once', (tester) async {
      await openPad(tester);

      await pressBack(tester);

      expect(find.text(l10n.titleDiscardChanges), findsNothing);
      expect(find.byType(SignaturePadScreen), findsNothing);
    });

    testWidgets('after drawing, back asks; Keep editing keeps the strokes', (
      tester,
    ) async {
      await openPad(tester);
      await draw(tester);

      await pressBack(tester);

      expect(find.text(l10n.titleDiscardChanges), findsOneWidget);
      expect(find.text(l10n.bodyDiscardSignature), findsOneWidget);
      await tester.tap(find.text(l10n.actionKeepEditing));
      await tester.pumpAndSettle();

      expect(find.byType(SignaturePadScreen), findsOneWidget);
      // Undo is still on, so the stroke is still there.
      final undo = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.undo),
      );
      expect(undo.onPressed, isNotNull);
    });

    testWidgets('after drawing, Discard leaves', (tester) async {
      await openPad(tester);
      await draw(tester);

      await pressBack(tester);
      await tester.tap(find.text(l10n.actionDiscard));
      await tester.pumpAndSettle();

      expect(find.byType(SignaturePadScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('the pad keeps clear of the side back-gesture strips', (
      tester,
    ) async {
      double padLeft() =>
          tester.getTopLeft(find.bySemanticsLabel(l10n.descSignHere)).dx;

      // 3-button navigation: no gesture strips, the normal 12 dp edge.
      await openPad(tester);
      final normal = padLeft();
      expect(normal, lessThan(30));

      // Gesture navigation: a 30 dp strip on each side.
      await tester.pumpWidget(const SizedBox());
      await openPad(
        tester,
        gestureInsets: const EdgeInsets.symmetric(horizontal: 30),
      );
      expect(padLeft(), greaterThanOrEqualTo(30));
      final right = tester
          .getTopRight(find.bySemanticsLabel(l10n.descSignHere))
          .dx;
      expect(right, lessThanOrEqualTo(360 - 30));
    });
  });
}
