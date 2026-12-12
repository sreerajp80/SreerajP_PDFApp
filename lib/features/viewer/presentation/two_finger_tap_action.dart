/// What a two-finger tap on the page does in the reader.
enum TwoFingerTapAction {
  /// In full screen: play or pause auto-scroll.
  toggle,

  /// In the normal reader: go to full screen and start auto-scroll at once.
  enterAndPlay,

  /// The Single page (side-to-side) view cannot auto-scroll: say why.
  explainSinglePage,

  /// Another mode (search, annotate, read aloud) is open: do nothing.
  ignore,
}

/// Decides what a two-finger tap does. A pure function, so it is easy to test.
///
/// [singlePageView] matters only when auto-scroll would start: in full screen
/// the toggle itself explains it (and a pause must always work).
TwoFingerTapAction twoFingerTapAction({
  required bool fullScreen,
  required bool canEnterFullScreen,
  required bool singlePageView,
}) {
  if (fullScreen) return TwoFingerTapAction.toggle;
  if (!canEnterFullScreen) return TwoFingerTapAction.ignore;
  if (singlePageView) return TwoFingerTapAction.explainSinglePage;
  return TwoFingerTapAction.enterAndPlay;
}
