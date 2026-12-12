/// Speed levels for full-screen auto-scroll.
///
/// The speed is in screen pixels per second, not document units, so a level
/// feels the same at any zoom.
abstract final class AutoScrollSpeed {
  /// The slowest level.
  static const int minLevel = 1;

  /// The fastest level.
  static const int maxLevel = 10;

  /// The level used before the reader has picked one.
  static const int defaultLevel = 4;

  /// Pixels per second at [minLevel].
  static const double slowestPixelsPerSecond = 15;

  /// Pixels per second at [maxLevel].
  static const double fastestPixelsPerSecond = 200;

  /// Brings any stored or computed level back into 1–10.
  static int clampLevel(int level) => level.clamp(minLevel, maxLevel);

  /// Screen pixels per second for [level]. The steps are even: each level
  /// adds the same amount.
  static double pixelsPerSecond(int level) {
    const step =
        (fastestPixelsPerSecond - slowestPixelsPerSecond) /
        (maxLevel - minLevel);
    return slowestPixelsPerSecond + (clampLevel(level) - minLevel) * step;
  }
}
