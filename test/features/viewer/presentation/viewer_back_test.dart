import 'package:flutter_test/flutter_test.dart';
import 'package:pdfapp/features/viewer/presentation/viewer_back.dart';

void main() {
  test('back leaves full screen first', () {
    expect(
      viewerBackStep(fullScreen: true, searching: false, annotating: false),
      ViewerBackStep.leaveFullScreen,
    );
    expect(
      viewerBackStep(fullScreen: true, searching: true, annotating: true),
      ViewerBackStep.leaveFullScreen,
    );
  });

  test('back closes search first', () {
    expect(
      viewerBackStep(searching: true, annotating: false),
      ViewerBackStep.closeSearch,
    );
    // Search wins even when annotate mode is also on.
    expect(
      viewerBackStep(searching: true, annotating: true),
      ViewerBackStep.closeSearch,
    );
  });

  test('then back leaves annotate mode', () {
    expect(
      viewerBackStep(searching: false, annotating: true),
      ViewerBackStep.leaveAnnotateMode,
    );
  });

  test('only then does back leave the PDF', () {
    expect(
      viewerBackStep(searching: false, annotating: false),
      ViewerBackStep.leave,
    );
  });

  test('pressing back again and again walks the order', () {
    var searching = true;
    var annotating = true;
    final steps = <ViewerBackStep>[];
    while (true) {
      final step = viewerBackStep(searching: searching, annotating: annotating);
      steps.add(step);
      if (step == ViewerBackStep.leave) break;
      if (step == ViewerBackStep.closeSearch) searching = false;
      if (step == ViewerBackStep.leaveAnnotateMode) annotating = false;
    }
    expect(steps, [
      ViewerBackStep.closeSearch,
      ViewerBackStep.leaveAnnotateMode,
      ViewerBackStep.leave,
    ]);
  });
}
