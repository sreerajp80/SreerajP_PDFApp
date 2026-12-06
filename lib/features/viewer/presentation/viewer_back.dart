/// What one back press does in the reader.
enum ViewerBackStep {
  /// Close the search bar and stay in the PDF.
  closeSearch,

  /// Leave annotate mode and stay in the PDF.
  leaveAnnotateMode,

  /// Leave the PDF.
  leave,
}

/// The reader's back order: the search bar closes first, then annotate mode,
/// and only then does back leave the PDF. The keyboard and the Contents drawer
/// handle back on their own before this is asked.
ViewerBackStep viewerBackStep({
  required bool searching,
  required bool annotating,
}) {
  if (searching) return ViewerBackStep.closeSearch;
  if (annotating) return ViewerBackStep.leaveAnnotateMode;
  return ViewerBackStep.leave;
}
