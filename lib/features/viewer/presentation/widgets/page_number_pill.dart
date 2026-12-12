import 'package:material_ui/material_ui.dart';

/// A small floating "Page 7 of 19" label for full-screen reading. It fades in
/// and out with [visible] and never takes touches.
class PageNumberPill extends StatelessWidget {
  const PageNumberPill({super.key, required this.visible, required this.text});

  final bool visible;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 250),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: scheme.inverseSurface.withValues(alpha: 0.8),
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Text(
              text,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: scheme.onInverseSurface),
            ),
          ),
        ),
      ),
    );
  }
}
