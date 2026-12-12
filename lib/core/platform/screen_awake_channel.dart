import 'package:flutter/services.dart';
import 'package:pdfapp/core/constants/app_constants.dart';

/// Keeps the screen from turning off while it is on, for example while the
/// reader auto-scrolls. Sets Android's `FLAG_KEEP_SCREEN_ON` on the window,
/// which needs no permission and ends when the app's window goes away.
class ScreenAwakeChannel {
  ScreenAwakeChannel({MethodChannel? method})
    : _method = method ?? const MethodChannel(AppConstants.channelScreen);

  final MethodChannel _method;

  /// Turns keep-screen-on on or off. A failure only means the normal screen
  /// timeout stays, so it is never thrown to the caller.
  Future<void> keepOn(bool on) async {
    try {
      await _method.invokeMethod<void>('keepScreenOn', {'on': on});
    } on PlatformException {
      // Not fatal: the screen may simply time out as usual.
    } on MissingPluginException {
      // No native side (tests, other platforms).
    }
  }
}
