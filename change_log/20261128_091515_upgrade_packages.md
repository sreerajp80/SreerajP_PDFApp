# Change log: Upgrade Dart/Flutter packages

Implements plan: `plans/20261128_091116_upgrade_packages.md` (option A — `flutter_zxing`
held at 3.1.1).

## Summary

All packages are upgraded to their latest versions except `flutter_zxing`, which stays on
3.1.1. `pdfrx` moved to its new major version 3, so the viewer's page layouts were rewritten
to use pdfrx's built-in layout strategies.

## Direct dependencies

| Package | Before | After |
|---|---|---|
| `pdfrx` | 2.6.5 | **3.2.0** (major) |
| `material_ui` | 1.5.0 | 1.11.1 |
| `cupertino_ui` | 1.1.1 | 1.1.7 |
| `flutter_riverpod` | 3.4.3 | 3.5.0 |
| `go_router` | 18.0.2 | 18.1.4 |
| `sqflite` | 2.4.4+1 | 2.4.6 |
| `crypto` | 3.0.7 | 3.0.8 |
| `unorm_dart` | 0.3.3 | 0.3.4 |
| `sqflite_common_ffi` (dev) | 2.4.3 | 2.4.7 |
| `flutter_zxing` | 3.1.1 | 3.1.1 (held) |

`pubspec.yaml` floors were raised to these versions. 36 packages changed in
`pubspec.lock` in total (transitive ones include `pdfrx_engine` 0.10.0, `pdfium_flutter` /
`pdfium_dart` 0.4.4, `sqlite3` 3.9.2, `archive` 4.7.1, `image` 4.13.1). No new package joined
the tree, and no license changed.

## Code changes for pdfrx 3

- `lib/features/viewer/presentation/widgets/page_layouts.dart` — `layoutFor(...)` now
  returns a `PdfPageLayoutStrategy` instead of a `PdfPageLayoutFunction?` (removed in
  pdfrx 3). The two hand-written layout functions are gone:
  - continuous, and auto on phones → `SequentialPagesLayout()` (vertical);
  - single → `SequentialPagesLayout(scrollDirection: Axis.horizontal)`;
  - book, and auto on wide screens/foldables → `FacingPagesLayout(coverPage: false)`,
    with half the hinge width added to the margin, as before.
  - New constant `kPageMargin` (8.0, same as pdfrx's default).
- `lib/features/viewer/presentation/viewer_screen.dart` — `layoutPages:` →
  `layoutStrategy:`.
- `test/features/viewer/presentation/page_layouts_test.dart` — rewritten: one test per
  view mode, plus the book cover-page and hinge-margin rules (7 tests, was 2).

No other code needed a change for the upgraded packages.

## Docs

- `docs/dependencies.md` — new versions; pdfrx note now says Flutter 3.50+ / Dart 3.14+;
  the `flutter_zxing` row says why it is held at 3.x.

## Checks

- `dart format` — clean.
- `flutter analyze` — no issues.
- `flutter test` — all 691 tests passed.
- **Not yet checked on a phone.** pdfrx 3 reworked layout and zoom. Please open a PDF in
  each view mode (auto, continuous, single, book), pinch-zoom (our `PinchZoomWrapper`),
  search highlights and annotation drawing. `FacingPagesLayout` may center pages a little
  differently from the old hand-written book layout.
- Android build not yet run.

## Follow-up

- Move `flutter_zxing` to 4.x as its own change: switch to `BarcodeScanner` and give it
  Malayalam and Sanskrit texts from the ARB files.

## Security impact

Version changes only; no new packages, licenses unchanged. The app still never loads PDFs
from a URL, so the HTTP cache code inside `pdfrx_engine` is not used.
