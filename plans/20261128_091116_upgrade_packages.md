# Upgrade Dart/Flutter packages

**Status:** completed

## What the issue is

After the move to Flutter 3.50.1, `flutter pub outdated` shows 37 packages with newer
versions. Most are small, safe updates. Two are **major** versions with breaking changes:

| Package | Now | Latest | Kind |
|---|---|---|---|
| `pdfrx` | 2.6.5 | 3.2.0 | **Major** — page layout API removed |
| `flutter_zxing` | 3.1.1 | 4.0.0 | **Major** — new engine; old scanner API deprecated |
| `material_ui` | 1.5.0 | 1.11.1 | minor |
| `cupertino_ui` | 1.1.1 | 1.1.7 | patch |
| `flutter_riverpod` | 3.4.3 | 3.5.0 | minor |
| `go_router` | 18.0.2 | 18.1.4 | minor |
| `sqflite` | 2.4.4+1 | 2.4.6 | patch |
| `crypto` | 3.0.7 | 3.0.8 | patch |
| `unorm_dart` | 0.3.3 | 0.3.4 | patch |
| `sqflite_common_ffi` (dev) | 2.4.3 | 2.4.7 | patch |
| ~27 transitive packages | — | — | follow the above |

A dry run shows **no new packages** join the tree. Licenses checked for the two majors:
`pdfrx` 3.2.0 and `pdfrx_engine` 0.10.0 are MIT; `flutter_zxing` 4.0.0 is MIT and still
uses zxing-cpp (Apache-2.0). Its new build hook compiles the bundled zxing-cpp source with
the NDK — it does not download anything.

## Breaking changes that touch our code

### pdfrx 3

- `PdfViewerParams.layoutPages`, `PdfViewerParams.margin` and `PdfPageLayoutFunction` are
  removed. We use all three in
  `lib/features/viewer/presentation/widgets/page_layouts.dart` (our own row and book-spread
  layouts) and `viewer_screen.dart`.
- pdfrx 3 now ships ready-made layouts that do what our hand-written code does:
  - `SequentialPagesLayout()` — vertical stack (our "continuous", the old default).
  - `SequentialPagesLayout(scrollDirection: Axis.horizontal)` — our "single" row.
  - `FacingPagesLayout(coverPage: false, margin: …)` — our "book" two-across spreads.
    `coverPage` must be `false` to keep our pairing (pages 1–2, 3–4 …); its default is `true`.
    The hinge gap of foldables goes into `margin`, as today.
- Changing the layout's fit mode now resets the zoom. We keep the default `PdfFitMode.none`,
  so this should not change what users see.

### flutter_zxing 4

- `ReaderWidget`, `Code`, `Format` still work but are **deprecated** (removed in 5.0).
  `flutter analyze` will report them, and the project rule is 0 issues.
- The new `BarcodeScanner` widget has built-in texts in only six languages (en, de, es, fr,
  ru, zh) — **not Malayalam or Sanskrit**. Using it means supplying our own texts for every
  string it shows, through its `texts:` parameter, from our ARB files.

## Options for flutter_zxing (your decision)

- **A (my pick): stay on 3.1.1 for now.** Upgrade everything else. Do the 4.0 move later as
  its own change, with time to test the camera on a real phone and add ml/sa texts. 4.0.0
  is brand new; a first major release of a rewritten engine is where bugs live.
- **B: upgrade to 4.0.0 and move to `BarcodeScanner` now.** More work, needs new ARB keys
  in all three languages, and must be tested on a phone with a real QR code.
- **C: upgrade to 4.0.0 but keep `ReaderWidget`** with `// ignore: deprecated_member_use`.
  Least work, but hides a warning and leaves the real migration for later. I do not
  recommend it.

The rest of this plan assumes **A**.

## Files to change

- `pubspec.yaml` — raise floors: `pdfrx: ^3.2.0`, `material_ui: ^1.11.1`,
  `cupertino_ui: ^1.1.7`, `flutter_riverpod: ^3.5.0`, `go_router: ^18.1.4`,
  `sqflite: ^2.4.6`, `crypto: ^3.0.8`, `unorm_dart: ^0.3.4`,
  `sqflite_common_ffi: ^2.4.7`. `flutter_zxing` stays `^3.1.1`.
- `pubspec.lock` — from `flutter pub upgrade`.
- `lib/features/viewer/presentation/widgets/page_layouts.dart` — replace our two
  hand-written layout functions with a `layoutFor(...)` that returns a
  `PdfPageLayoutStrategy` (`SequentialPagesLayout` / `FacingPagesLayout`). Smaller file.
- `lib/features/viewer/presentation/viewer_screen.dart` — `layoutPages:` →
  `layoutStrategy:`.
- `test/features/viewer/presentation/page_layouts_test.dart` — test that each view mode
  gives the right strategy (vertical, horizontal, facing with `coverPage: false`, hinge gap
  added to margin).
- Any other file that `flutter analyze` flags after the upgrade (fixed in the same way;
  listed in the change log).
- `docs/dependencies.md` — new versions for the upgraded rows; pdfrx note "Needs Flutter
  3.50+ / Dart 3.14+".

## Plan for the fix

1. Edit `pubspec.yaml`, run `flutter pub upgrade`.
2. Migrate the page layouts and the viewer call.
3. `dart format .`, `flutter analyze` (0 issues), `flutter test` (all pass).
4. Update `docs/dependencies.md`.
5. Change log; plan → `completed`.
6. You test on a phone: open a PDF in each view mode (auto, continuous, single, book),
   pinch-zoom, search highlight, annotation drawing. pdfrx is the core of the app, so this
   manual check matters more than the unit tests.

## Risks

- pdfrx 3 changes zoom and layout code a lot. Our `PinchZoomWrapper` drives the
  controller's matrix by hand; it may behave a little differently. Only a phone test shows it.
- `FacingPagesLayout` centers pages slightly differently from our own code.

## Security impact

Dependencies change (versions only, no new packages, licenses unchanged, no new network
code used). pdfrx_engine has HTTP-cache code for loading PDFs from URLs; the app never
uses URL loading, so nothing changes there.
