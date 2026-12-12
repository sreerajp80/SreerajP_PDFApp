/// What one back press does in the reader.
enum ViewerBackStep {
  /// Leave full-screen reading and stay in the PDF.
  leaveFullScreen,

  /// Close the search bar and stay in the PDF.
  closeSearch,

  /// Leave annotate mode and stay in the PDF.
  leaveAnnotateMode,

  /// Leave the PDF.
  leave,
}

/// The reader's back order: full screen ends first, then the search bar
/// closes, then annotate mode ends, and only then does back leave the PDF.
/// The keyboard and the Contents drawer handle back on their own before this
/// is asked.
ViewerBackStep viewerBackStep({
  bool fullScreen = false,
  required bool searching,
  required bool annotating,
}) {
  if (fullScreen) return ViewerBackStep.leaveFullScreen;
  if (searching) return ViewerBackStep.closeSearch;
  if (annotating) return ViewerBackStep.leaveAnnotateMode;
  return ViewerBackStep.leave;
}
