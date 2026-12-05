import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/features/viewer/presentation/providers.dart';

/// The picture of a recent file's first page, or a plain page placeholder when
/// there is none yet (never opened since this feature, a password-protected
/// file, or the cache was cleared). It never shows an error.
///
/// Decorative: the file's name is always shown next to it, so it is hidden
/// from screen readers.
class RecentThumbnail extends ConsumerWidget {
  const RecentThumbnail({
    super.key,
    required this.fingerprint,
    required this.width,
    required this.height,
    this.radius = 10,
  });

  final String fingerprint;
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final file = ref.watch(recentThumbnailProvider(fingerprint)).value;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.picture_as_pdf_outlined,
          size: width < 60 ? 20 : 32,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );

    return ExcludeSemantics(
      child: Container(
        width: width,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: file == null
            ? placeholder
            : Image.file(
                file,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                cacheWidth: (width * dpr).round(),
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
