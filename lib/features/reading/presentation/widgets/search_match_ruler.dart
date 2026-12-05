import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/features/reading/domain/search_hit.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

/// A thin bar under the reader while Find is open. It shows where in the
/// document the matches are: one tall tick for every page with a match, and a
/// marker for the page on screen. Tapping the bar jumps to the nearest page
/// that has a match.
///
/// It grows while the search runs, because [state] grows. It draws nothing
/// until something has been typed.
class SearchMatchRuler extends StatelessWidget {
  const SearchMatchRuler({
    super.key,
    required this.state,
    required this.pageCount,
    required this.currentPage,
    required this.onPageSelected,
  });

  final SearchState state;
  final int pageCount;

  /// The 1-based page on screen.
  final int currentPage;

  /// Called with the 1-based page to go to.
  final ValueChanged<int> onPageSelected;

  /// The bar's height. Tall enough to be an easy touch target.
  static const double height = 44;

  /// The pages that have at least one match, in order.
  static List<int> pagesWithHits(SearchState state) {
    final pages = <int>{for (final hit in state.hits) hit.pageNumber}.toList()
      ..sort();
    return pages;
  }

  /// The 1-based page under [dx] on a bar [width] wide.
  static int pageAt(double dx, double width, int pageCount) {
    if (pageCount <= 1 || width <= 0) return 1;
    final fraction = (dx / width).clamp(0.0, 1.0);
    return (fraction * (pageCount - 1)).round() + 1;
  }

  /// The page in [hitPages] closest to [page], or null when there are none.
  /// On a tie the earlier page wins.
  static int? nearestHitPage(List<int> hitPages, int page) {
    int? best;
    for (final p in hitPages) {
      if (best == null || (p - page).abs() < (best - page).abs()) best = p;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    if (!state.hasQuery || pageCount <= 0) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final hitPages = pagesWithHits(state);

    return Semantics(
      container: true,
      label: l10n.descSearchRulerSummary(hitPages.length),
      child: Material(
        color: scheme.surfaceContainer,
        child: SafeArea(
          top: false,
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    final target = nearestHitPage(
                      hitPages,
                      pageAt(details.localPosition.dx, width, pageCount),
                    );
                    if (target != null) onPageSelected(target);
                  },
                  child: SizedBox(
                    height: height,
                    width: width,
                    child: CustomPaint(
                      painter: _RulerPainter(
                        hitPages: hitPages,
                        pageCount: pageCount,
                        currentPage: currentPage,
                        lineColor: scheme.outlineVariant,
                        hitColor: scheme.onSurface,
                        currentColor: scheme.primary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter({
    required this.hitPages,
    required this.pageCount,
    required this.currentPage,
    required this.lineColor,
    required this.hitColor,
    required this.currentColor,
  });

  final List<int> hitPages;
  final int pageCount;
  final int currentPage;
  final Color lineColor;
  final Color hitColor;
  final Color currentColor;

  double _x(int page, double width) =>
      pageCount <= 1 ? width / 2 : width * (page - 1) / (pageCount - 1);

  @override
  void paint(Canvas canvas, Size size) {
    final baseline = size.height / 2 + 8;
    canvas.drawLine(
      Offset(0, baseline),
      Offset(size.width, baseline),
      Paint()
        ..color = lineColor
        ..strokeWidth = 1,
    );

    final tick = Paint()
      ..color = hitColor
      ..strokeWidth = 1.5;
    for (final page in hitPages) {
      final x = _x(page, size.width);
      canvas.drawLine(Offset(x, baseline), Offset(x, baseline - 14), tick);
    }

    final x = _x(currentPage.clamp(1, pageCount), size.width);
    canvas.drawLine(
      Offset(x, baseline + 2),
      Offset(x, baseline - 20),
      Paint()
        ..color = currentColor
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.hitPages.length != hitPages.length ||
      old.pageCount != pageCount ||
      old.currentPage != currentPage ||
      old.lineColor != lineColor ||
      old.hitColor != hitColor ||
      old.currentColor != currentColor;
}
