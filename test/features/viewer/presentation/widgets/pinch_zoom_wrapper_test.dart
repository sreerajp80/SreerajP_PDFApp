import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/pinch_zoom_wrapper.dart';
import 'package:pdfrx/pdfrx.dart' hide PdfDocumentRef;

Duration _ms(int value) => Duration(milliseconds: value);

void main() {
  late int taps;
  late List<int> counts;

  Future<void> pumpWrapper(WidgetTester tester) async {
    taps = 0;
    counts = [];
    await tester.pumpWidget(
      PinchZoomWrapper(
        // Never attached to a viewer, so pinch does nothing here; only the
        // finger tracking is tested.
        controller: PdfViewerController(),
        onTwoFingerTap: () => taps++,
        onPointerCountChanged: counts.add,
        child: const SizedBox.expand(),
      ),
    );
  }

  testWidgets('two quick fingers that do not move are a tap', (tester) async {
    await pumpWrapper(tester);
    final a = await tester.createGesture(pointer: 1);
    final b = await tester.createGesture(pointer: 2);
    await a.down(const Offset(100, 300), timeStamp: _ms(0));
    await b.down(const Offset(200, 300), timeStamp: _ms(40));
    await a.up(timeStamp: _ms(150));
    await b.up(timeStamp: _ms(170));
    expect(taps, 1);
    expect(counts, [1, 2, 1, 0]);
  });

  testWidgets('a pinch is not a tap', (tester) async {
    await pumpWrapper(tester);
    final a = await tester.createGesture(pointer: 1);
    final b = await tester.createGesture(pointer: 2);
    await a.down(const Offset(100, 300), timeStamp: _ms(0));
    await b.down(const Offset(200, 300), timeStamp: _ms(20));
    await b.moveTo(const Offset(260, 300), timeStamp: _ms(80));
    await a.up(timeStamp: _ms(150));
    await b.up(timeStamp: _ms(160));
    expect(taps, 0);
  });

  testWidgets('fingers held too long are not a tap', (tester) async {
    await pumpWrapper(tester);
    final a = await tester.createGesture(pointer: 1);
    final b = await tester.createGesture(pointer: 2);
    await a.down(const Offset(100, 300), timeStamp: _ms(0));
    await b.down(const Offset(200, 300), timeStamp: _ms(20));
    await a.up(timeStamp: _ms(500));
    await b.up(timeStamp: _ms(520));
    expect(taps, 0);
  });

  testWidgets('a second finger landing late is not a tap', (tester) async {
    await pumpWrapper(tester);
    final a = await tester.createGesture(pointer: 1);
    final b = await tester.createGesture(pointer: 2);
    await a.down(const Offset(100, 300), timeStamp: _ms(0));
    await b.down(const Offset(200, 300), timeStamp: _ms(200));
    await a.up(timeStamp: _ms(240));
    await b.up(timeStamp: _ms(260));
    expect(taps, 0);
  });

  testWidgets('one finger is never a two-finger tap', (tester) async {
    await pumpWrapper(tester);
    final a = await tester.createGesture(pointer: 1);
    await a.down(const Offset(100, 300), timeStamp: _ms(0));
    await a.up(timeStamp: _ms(50));
    expect(taps, 0);
  });

  testWidgets('three fingers are not a two-finger tap', (tester) async {
    await pumpWrapper(tester);
    final a = await tester.createGesture(pointer: 1);
    final b = await tester.createGesture(pointer: 2);
    final c = await tester.createGesture(pointer: 3);
    await a.down(const Offset(100, 300), timeStamp: _ms(0));
    await b.down(const Offset(200, 300), timeStamp: _ms(20));
    await c.down(const Offset(300, 300), timeStamp: _ms(30));
    await a.up(timeStamp: _ms(100));
    await b.up(timeStamp: _ms(110));
    await c.up(timeStamp: _ms(120));
    expect(taps, 0);
  });
}
