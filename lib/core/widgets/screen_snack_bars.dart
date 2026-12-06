import 'package:material_ui/material_ui.dart';

/// Shows snackbars that belong to one screen and never outlive it.
///
/// The app has one [ScaffoldMessenger] for all screens, so a plain
/// `ScaffoldMessenger.of(context).showSnackBar(...)` keeps showing after its
/// screen has closed. A snackbar with an action does not even hide by itself
/// (`SnackBar.persist` is true when there is an action). Its button then runs
/// code for a screen that no longer exists, so it does nothing.
///
/// A screen that mixes this in shows its message with [showScreenSnackBar].
/// When the screen is disposed, that message is removed if it is still up.
mixin ScreenSnackBars<T extends StatefulWidget> on State<T> {
  // Saved here, because dispose() must not look up inherited widgets.
  ScaffoldMessengerState? _messenger;

  /// The message this screen is showing, or null once it has closed.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  /// Shows [snackBar] at once, replacing any message on screen or waiting in
  /// the queue. Because it is shown first, it stays the current message until
  /// it closes, so [dispose] can safely remove "the current" one.
  void showScreenSnackBar(SnackBar snackBar) {
    final messenger = _messenger;
    if (messenger == null) return;
    // Drop the queue, then the current message, without waiting for its
    // exit animation, so the new one becomes current right away.
    messenger
      ..clearSnackBars()
      ..removeCurrentSnackBar();
    final controller = messenger.showSnackBar(snackBar);
    _shown = controller;
    controller.closed.then((_) {
      if (identical(_shown, controller)) _shown = null;
    });
  }

  @override
  void dispose() {
    final shown = _shown;
    final messenger = _messenger;
    if (shown != null && messenger != null) {
      // The widget tree is locked during dispose(), so the messenger cannot
      // rebuild now. Remove the message straight after this frame, if it is
      // still this screen's (it may have closed in the meantime).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (identical(_shown, shown) && messenger.mounted) {
          _shown = null;
          messenger.removeCurrentSnackBar();
        }
      });
    }
    super.dispose();
  }
}
