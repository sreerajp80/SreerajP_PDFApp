import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/features/viewer/domain/double_tap_zoom.dart';

void main() {
  group('stored value', () {
    test('known values map to their mode', () {
      expect(
        DoubleTapZoomMode.fromStorage('fit_width'),
        DoubleTapZoomMode.fitWidth,
      );
      expect(
        DoubleTapZoomMode.fromStorage('zoom_200'),
        DoubleTapZoomMode.zoom200,
      );
    });

    test('unknown or missing values fall back to fit width', () {
      expect(DoubleTapZoomMode.fromStorage(null), DoubleTapZoomMode.fitWidth);
      expect(DoubleTapZoomMode.fromStorage('x'), DoubleTapZoomMode.fitWidth);
    });
  });

  group('fit width', () {
    test('first tap fits the width and keeps the old zoom', () {
      final step = doubleTapZoomStep(
        mode: DoubleTapZoomMode.fitWidth,
        currentZoom: 1.3,
        fitWidthZoom: 0.6,
      );
      expect(step.zoom, 0.6);
      expect(step.savedZoom, 1.3);
    });

    test('second tap goes back to the old zoom', () {
      final step = doubleTapZoomStep(
        mode: DoubleTapZoomMode.fitWidth,
        currentZoom: 0.605,
        fitWidthZoom: 0.6,
        savedZoom: 1.3,
      );
      expect(step.zoom, 1.3);
      expect(step.savedZoom, isNull);
    });

    test('already at fit width with nothing saved goes to 100%', () {
      final step = doubleTapZoomStep(
        mode: DoubleTapZoomMode.fitWidth,
        currentZoom: 0.6,
        fitWidthZoom: 0.6,
      );
      expect(step.zoom, 1.0);
      expect(step.savedZoom, isNull);
    });
  });

  group('200%', () {
    test('first tap goes to 2.0 and keeps the old zoom', () {
      final step = doubleTapZoomStep(
        mode: DoubleTapZoomMode.zoom200,
        currentZoom: 0.6,
        fitWidthZoom: 0.6,
      );
      expect(step.zoom, 2.0);
      expect(step.savedZoom, 0.6);
    });

    test('second tap goes back to the old zoom', () {
      final step = doubleTapZoomStep(
        mode: DoubleTapZoomMode.zoom200,
        currentZoom: 2.0,
        fitWidthZoom: 0.6,
        savedZoom: 0.9,
      );
      expect(step.zoom, 0.9);
      expect(step.savedZoom, isNull);
    });

    test('already at 200% with nothing saved goes to fit width', () {
      final step = doubleTapZoomStep(
        mode: DoubleTapZoomMode.zoom200,
        currentZoom: 2.0,
        fitWidthZoom: 0.6,
      );
      expect(step.zoom, 0.6);
    });

    test('a saved zoom equal to the target is not used to go back', () {
      final step = doubleTapZoomStep(
        mode: DoubleTapZoomMode.zoom200,
        currentZoom: 2.0,
        fitWidthZoom: 0.6,
        savedZoom: 2.01,
      );
      expect(step.zoom, 0.6);
    });
  });
}
