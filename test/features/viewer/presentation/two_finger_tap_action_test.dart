import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/features/viewer/presentation/two_finger_tap_action.dart';

void main() {
  group('twoFingerTapAction', () {
    test('in full screen it always toggles play / pause', () {
      for (final single in [true, false]) {
        for (final canEnter in [true, false]) {
          expect(
            twoFingerTapAction(
              fullScreen: true,
              canEnterFullScreen: canEnter,
              singlePageView: single,
            ),
            TwoFingerTapAction.toggle,
          );
        }
      }
    });

    test('in the normal reader it enters full screen and plays', () {
      expect(
        twoFingerTapAction(
          fullScreen: false,
          canEnterFullScreen: true,
          singlePageView: false,
        ),
        TwoFingerTapAction.enterAndPlay,
      );
    });

    test('in the Single page view it explains instead', () {
      expect(
        twoFingerTapAction(
          fullScreen: false,
          canEnterFullScreen: true,
          singlePageView: true,
        ),
        TwoFingerTapAction.explainSinglePage,
      );
    });

    test('with search, annotate or read aloud open it does nothing', () {
      for (final single in [true, false]) {
        expect(
          twoFingerTapAction(
            fullScreen: false,
            canEnterFullScreen: false,
            singlePageView: single,
          ),
          TwoFingerTapAction.ignore,
        );
      }
    });
  });
}
