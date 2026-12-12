import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:pdfapp/features/viewer/domain/auto_scroll_speed.dart';

/// Moves the reader's pages up by themselves, once per screen frame, at the
/// chosen speed level.
///
/// It does not know about pdfrx: [scrollBy] moves the view down by a number
/// of screen pixels and returns false when the view could not move (the end of
/// the document). That keeps this class small and easy to test.
class AutoScrollController extends ChangeNotifier {
  AutoScrollController({
    required TickerProvider vsync,
    required this.scrollBy,
    int level = AutoScrollSpeed.defaultLevel,
  }) : _level = AutoScrollSpeed.clampLevel(level) {
    _ticker = vsync.createTicker(_onTick);
  }

  /// Moves the view by [dy] screen pixels. Returns false if it did not move.
  final bool Function(double dy) scrollBy;

  late final Ticker _ticker;

  int _level;
  bool _playing = false;
  int _holds = 0;
  Duration? _lastTick;

  /// Movement smaller than one pixel is saved up here, so slow speeds still
  /// move smoothly instead of not at all.
  double _carry = 0;

  /// The speed level, 1 to 10.
  int get level => _level;

  /// Whether auto-scroll is on (it may still be held by a finger).
  bool get playing => _playing;

  /// Whether a finger is on the screen, which stops the movement for now.
  bool get held => _holds > 0;

  void play() {
    if (_playing) return;
    _playing = true;
    _lastTick = null;
    _carry = 0;
    if (!_ticker.isActive) _ticker.start();
    notifyListeners();
  }

  void pause() {
    if (!_playing) return;
    _playing = false;
    if (_ticker.isActive) _ticker.stop();
    notifyListeners();
  }

  void toggle() => _playing ? pause() : play();

  /// One level faster. Returns false at the top level.
  bool faster() => _setLevel(_level + 1);

  /// One level slower. Returns false at the bottom level.
  bool slower() => _setLevel(_level - 1);

  bool _setLevel(int value) {
    final next = AutoScrollSpeed.clampLevel(value);
    if (next == _level) return false;
    _level = next;
    notifyListeners();
    return true;
  }

  /// A finger touched the screen: stop moving until [release].
  void hold() {
    _holds++;
    if (_holds == 1) notifyListeners();
  }

  /// A finger left the screen. Movement goes on once no finger is down.
  void release() {
    if (_holds == 0) return;
    _holds--;
    if (_holds == 0) {
      // Do not jump to make up for the time the finger was down.
      _lastTick = null;
      notifyListeners();
    }
  }

  /// Forgets every finger, for when the touch tracking is reset.
  void releaseAll() {
    if (_holds == 0) return;
    _holds = 0;
    _lastTick = null;
    notifyListeners();
  }

  void _onTick(Duration elapsed) {
    final last = _lastTick;
    _lastTick = elapsed;
    if (!_playing || held || last == null) return;
    final seconds =
        (elapsed - last).inMicroseconds / Duration.microsecondsPerSecond;
    // A long gap (app was busy) must not make the page jump.
    if (seconds <= 0 || seconds > 0.25) return;
    _carry += AutoScrollSpeed.pixelsPerSecond(_level) * seconds;
    if (_carry < 0.5) return;
    final dy = _carry;
    _carry = 0;
    if (!scrollBy(dy)) pause(); // reached the end
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
