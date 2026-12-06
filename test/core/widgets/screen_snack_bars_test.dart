import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/core/widgets/screen_snack_bars.dart';

/// A screen that shows its messages through [ScreenSnackBars].
class _OwnerScreen extends StatefulWidget {
  const _OwnerScreen();

  @override
  State<_OwnerScreen> createState() => _OwnerScreenState();
}

class _OwnerScreenState extends State<_OwnerScreen>
    with ScreenSnackBars<_OwnerScreen> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          TextButton(
            onPressed: () {
              _count++;
              showScreenSnackBar(
                SnackBar(
                  content: Text('owned $_count'),
                  action: SnackBarAction(label: 'Act', onPressed: () {}),
                ),
              );
            },
            child: const Text('show owned'),
          ),
          TextButton(
            onPressed: () => showScreenSnackBar(
              const SnackBar(
                content: Text('short'),
                duration: Duration(seconds: 1),
              ),
            ),
            child: const Text('show short'),
          ),
          TextButton(
            onPressed: () =>
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('other'))),
            child: const Text('show other'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('close'),
          ),
        ],
      ),
    );
  }
}

void main() {
  Future<void> openOwner(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const _OwnerScreen()),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('a message with an action is removed when its screen closes', (
    tester,
  ) async {
    await openOwner(tester);
    await tester.tap(find.text('show owned'));
    await tester.pumpAndSettle();
    expect(find.text('owned 1'), findsOneWidget);

    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();

    expect(find.text('open'), findsOneWidget);
    expect(find.text('owned 1'), findsNothing);
    expect(find.text('Act'), findsNothing);
  });

  testWidgets('a new message replaces the old one at once', (tester) async {
    await openOwner(tester);
    await tester.tap(find.text('show owned'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('show owned'));
    await tester.pumpAndSettle();

    expect(find.text('owned 1'), findsNothing);
    expect(find.text('owned 2'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('a message that is not the screen\'s own is left alone', (
    tester,
  ) async {
    await openOwner(tester);
    await tester.tap(find.text('show short'));
    await tester.pumpAndSettle();
    // Let the short message time out and close.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('short'), findsNothing);

    await tester.tap(find.text('show other'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();

    expect(find.text('other'), findsOneWidget);
  });
}
