import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/features/viewer/domain/auto_scroll_speed.dart';

void main() {
  test('level 1 is the slowest and level 10 the fastest', () {
    expect(AutoScrollSpeed.pixelsPerSecond(1), 15);
    expect(AutoScrollSpeed.pixelsPerSecond(10), 200);
  });

  test('each level adds the same amount', () {
    final steps = [
      for (var level = 2; level <= 10; level++)
        AutoScrollSpeed.pixelsPerSecond(level) -
            AutoScrollSpeed.pixelsPerSecond(level - 1),
    ];
    for (final step in steps) {
      expect(step, closeTo(steps.first, 1e-9));
    }
  });

  test('levels outside 1 to 10 are brought back in', () {
    expect(AutoScrollSpeed.clampLevel(0), 1);
    expect(AutoScrollSpeed.clampLevel(-5), 1);
    expect(AutoScrollSpeed.clampLevel(11), 10);
    expect(AutoScrollSpeed.pixelsPerSecond(99), 200);
  });

  test('the default level is inside the range', () {
    expect(
      AutoScrollSpeed.clampLevel(AutoScrollSpeed.defaultLevel),
      AutoScrollSpeed.defaultLevel,
    );
  });
}
