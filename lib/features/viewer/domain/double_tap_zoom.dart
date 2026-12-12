/// What a double tap in the normal reader does, from the Reader setting
/// "Double-tap zoom".
enum DoubleTapZoomMode {
  /// Zoom so the page fits the screen width.
  fitWidth('fit_width'),

  /// Zoom to 200% (zoom 2.0, the scale "Reset zoom" calls 100%).
  zoom200('zoom_200');

  const DoubleTapZoomMode(this.storageValue);

  /// The value saved in the settings.
  final String storageValue;

  /// An unknown or missing stored value falls back to fit width.
  static DoubleTapZoomMode fromStorage(String? value) => values.firstWhere(
    (m) => m.storageValue == value,
    orElse: () => DoubleTapZoomMode.fitWidth,
  );
}

/// The result of one double tap: the zoom to go to, and the zoom to keep so
/// the next double tap can go back to it (null clears it).
class DoubleTapZoomStep {
  const DoubleTapZoomStep({required this.zoom, required this.savedZoom});

  final double zoom;
  final double? savedZoom;
}

/// Works out one double tap.
///
/// - Not at the target yet: go to the target and keep [currentZoom].
/// - Already at the target (within 2%): go back to [savedZoom]. With nothing
///   saved, go to fit width for 200%, and to 100% for fit width.
DoubleTapZoomStep doubleTapZoomStep({
  required DoubleTapZoomMode mode,
  required double currentZoom,
  required double fitWidthZoom,
  double? savedZoom,
}) {
  final target = switch (mode) {
    DoubleTapZoomMode.fitWidth => fitWidthZoom,
    DoubleTapZoomMode.zoom200 => 2.0,
  };
  if (!_near(currentZoom, target)) {
    return DoubleTapZoomStep(zoom: target, savedZoom: currentZoom);
  }
  final back = savedZoom != null && !_near(savedZoom, target)
      ? savedZoom
      : switch (mode) {
          DoubleTapZoomMode.fitWidth => 1.0,
          DoubleTapZoomMode.zoom200 => fitWidthZoom,
        };
  return DoubleTapZoomStep(zoom: back, savedZoom: null);
}

bool _near(double a, double b) => (a - b).abs() <= b.abs() * 0.02;
