import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/core/format/display_format.dart';
import 'package:pdfapp/features/viewer/domain/auto_scroll_speed.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

/// The small floating control strip shown in full-screen reading: play or
/// pause, slower, the speed level, faster, and exit full screen.
class AutoScrollStrip extends StatelessWidget {
  const AutoScrollStrip({
    super.key,
    required this.playing,
    required this.level,
    required this.onPlayPause,
    required this.onSlower,
    required this.onFaster,
    required this.onExit,
  });

  final bool playing;
  final int level;
  final VoidCallback onPlayPause;
  final VoidCallback onSlower;
  final VoidCallback onFaster;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh.withValues(alpha: 0.92),
      elevation: 3,
      shape: const StadiumBorder(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
              tooltip: playing
                  ? l10n.tooltipAutoScrollPause
                  : l10n.tooltipAutoScrollPlay,
              onPressed: onPlayPause,
            ),
            IconButton(
              icon: const Icon(Icons.remove),
              tooltip: l10n.tooltipAutoScrollSlower,
              onPressed: level > AutoScrollSpeed.minLevel ? onSlower : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                autoScrollSpeedText(l10n, level),
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: l10n.tooltipAutoScrollFaster,
              onPressed: level < AutoScrollSpeed.maxLevel ? onFaster : null,
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.fullscreen_exit),
              tooltip: l10n.actionExitFullScreen,
              onPressed: onExit,
            ),
          ],
        ),
      ),
    );
  }
}

/// "Speed 4", with the number in the reader's language.
String autoScrollSpeedText(AppLocalizations l10n, int level) =>
    l10n.labelAutoScrollSpeed(DisplayFormat.decimal(level, l10n.localeName));

/// The short "Speed N" label shown in the middle of the screen after a
/// double-tap changes the speed. It fades in and out with [visible].
class AutoScrollSpeedToast extends StatelessWidget {
  const AutoScrollSpeedToast({
    super.key,
    required this.visible,
    required this.level,
  });

  final bool visible;
  final int level;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 150),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.inverseSurface.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Text(
              autoScrollSpeedText(l10n, level),
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: scheme.onInverseSurface),
            ),
          ),
        ),
      ),
    );
  }
}
