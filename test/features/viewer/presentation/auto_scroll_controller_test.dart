import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/features/viewer/domain/auto_scroll_speed.dart';
import 'package:pdfapp/features/viewer/presentation/auto_scroll_controller.dart';

/// A pretend view: [scrolled] grows with each move, up to [limit].
class _FakeView {
  _FakeView({this.limit = double.infinity});

  final double limit;
  double scrolled = 0;

  bool scrollBy(double dy) {
    final before = scrolled;
    scrolled = (scrolled + dy).clamp(0, limit).toDouble();
    return scrolled != before;
  }
}

/// Runs the frames for [seconds] in 1/60 s steps.
Future<void> _run(WidgetTester tester, double seconds) async {
  final frames = (seconds * 60).round();
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('moves at the chosen speed while playing', (tester) async {
    final view = _FakeView();
    final auto = AutoScrollController(
      vsync: const TestVSync(),
      scrollBy: view.scrollBy,
      level: 10,
    )..play();
    await _run(tester, 1);
    // About one second at level 10 (one frame is used to start the clock).
    expect(view.scrolled, closeTo(AutoScrollSpeed.pixelsPerSecond(10), 10));
    auto.dispose();
  });

  testWidgets('does not move before play or after pause', (tester) async {
    final view = _FakeView();
    final auto = AutoScrollController(
      vsync: const TestVSync(),
      scrollBy: view.scrollBy,
    );
    await _run(tester, 0.5);
    expect(view.scrolled, 0);

    auto.play();
    await _run(tester, 0.5);
    auto.pause();
    final stoppedAt = view.scrolled;
    expect(stoppedAt, greaterThan(0));
    await _run(tester, 0.5);
    expect(view.scrolled, stoppedAt);
    auto.dispose();
  });

  testWidgets('a finger on the screen holds it, lifting goes on', (
    tester,
  ) async {
    final view = _FakeView();
    final auto = AutoScrollController(
      vsync: const TestVSync(),
      scrollBy: view.scrollBy,
    )..play();
    await _run(tester, 0.2);
    auto.hold();
    final heldAt = view.scrolled;
    await _run(tester, 0.5);
    expect(view.scrolled, heldAt);
    expect(auto.playing, isTrue);

    auto.release();
    await _run(tester, 0.3);
    expect(view.scrolled, greaterThan(heldAt));
    auto.dispose();
  });

  testWidgets('stops by itself at the end of the document', (tester) async {
    final view = _FakeView(limit: 20);
    final auto = AutoScrollController(
      vsync: const TestVSync(),
      scrollBy: view.scrollBy,
      level: 10,
    )..play();
    await _run(tester, 1);
    expect(view.scrolled, 20);
    expect(auto.playing, isFalse);
    auto.dispose();
  });

  testWidgets('slow speeds still move smoothly', (tester) async {
    final view = _FakeView();
    final auto = AutoScrollController(
      vsync: const TestVSync(),
      scrollBy: view.scrollBy,
      level: 1,
    )..play();
    await _run(tester, 1);
    expect(view.scrolled, closeTo(AutoScrollSpeed.pixelsPerSecond(1), 2));
    auto.dispose();
  });

  test('speed stays between 1 and 10', () {
    final auto = AutoScrollController(
      vsync: const TestVSync(),
      scrollBy: (_) => true,
      level: 9,
    );
    expect(auto.faster(), isTrue);
    expect(auto.level, 10);
    expect(auto.faster(), isFalse);
    expect(auto.level, 10);

    final slow = AutoScrollController(
      vsync: const TestVSync(),
      scrollBy: (_) => true,
      level: 1,
    );
    expect(slow.slower(), isFalse);
    expect(slow.level, 1);
    auto.dispose();
    slow.dispose();
  });

  test('a stored level outside the range is clamped', () {
    final auto = AutoScrollController(
      vsync: const TestVSync(),
      scrollBy: (_) => true,
      level: 42,
    );
    expect(auto.level, AutoScrollSpeed.maxLevel);
    auto.dispose();
  });
}
