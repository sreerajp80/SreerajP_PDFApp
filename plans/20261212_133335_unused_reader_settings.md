# Make four unused Reader settings work

**Status:** completed

## The issue

Settings › Reader shows four settings that are saved but **never read by the reader**, so
changing them does nothing. This breaks the project rule "never a dead button". Found while
fixing Double-tap zoom ([plans/20261212_132853_double_tap_zoom_setting.md](20261212_132853_double_tap_zoom_setting.md)).

| Setting | Provider | Stored values | What happens today |
|---|---|---|---|
| Remember position | `rememberReadingPositionProvider` | bool, default on | Always remembers |
| Page indicator | `showPageIndicatorProvider` | bool, default on | Nothing |
| Invert PDF Colors | `pdfInvertColorsProvider` | bool, default off | Every file opens in normal colours |
| Default Page Layout | `defaultPageLayoutProvider` | `auto` / `continuous` / `single_page`, default `continuous` | New files always open Continuous |

Two smaller problems found on the way:

- The "Remember position" subtitle says it also restores the **zoom level**. It never did,
  and this plan does not add it. The text will be made honest.
- Device sync accepts only `continuous` and `single_page` for the default layout, so a
  phone set to **Auto** cannot send that choice (`synced_setting.dart`).

## The fix, setting by setting

### 1. Invert PDF Colors (opens files in night colours)

- When a file opens, the reader starts with night colours if the setting is on.
- The ⋮ menu "Invert colours" still switches it for this file only, as today. It does not
  change the setting.

### 2. Default Page Layout

- A file with **no saved view mode** opens in the default layout: Auto, Continuous, or
  Single page.
- A view mode the reader picked for that file still wins (saved per file, as today).
- Very large files still open in Single page (the large-file safeguard wins).

### 3. Remember position

When **on**: as today.

When **off**, the app does not keep or use the last page anywhere:

- The reader opens every file at page 1, and does not save the page or the per-file view
  mode.
- Home does not show the **Continue reading** card or the "% read" progress, and neither
  does See all, because those come from the saved page and would be out of date or wrong.
  (Otherwise "Resume" would open page 1, which is a broken promise.)
- Pages already saved are **kept, not deleted**. Turning the setting back on brings them
  back. Nothing is lost by trying the switch.

### 4. Page indicator

The normal reader already shows "Page 7 of 19" in the bottom bar, and that is also the
"go to page" button, so it must stay. Full screen (added today) has **no** page number.

So this setting controls a small floating **"Page 7 of 19" pill in full screen**:

- It appears while the page moves (by hand or by auto-scroll) and fades out 1.5 seconds
  after it stops, so it does not sit on the text.
- With auto-scroll playing it shows when the page number changes, then fades.
- Off = no pill.
- The subtitle changes to match: "Show the page number in full screen".

## Files to change

| File | Change |
|---|---|
| `lib/features/viewer/presentation/viewer_screen.dart` | Read the four settings: start colours, default layout, skip restore/save when not remembering, full-screen page pill |
| **new** `lib/features/viewer/domain/default_page_layout.dart` | Map stored layout value → `PdfViewMode` (unknown → Continuous). Pure, tested |
| **new** `lib/features/viewer/presentation/widgets/page_number_pill.dart` | The fading pill |
| `lib/features/viewer/presentation/home_screen.dart` (+ `all_recents_screen.dart`, `widgets/recent_shelf.dart` if needed) | Hide Continue reading and "% read" when Remember position is off |
| `lib/features/nearby_transfer/domain/synced_setting.dart` | Accept `auto` for the default layout |
| `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` | New text for `descSaveLastPositionSubtitle` (no zoom) and `descShowPageIndicatorSubtitle` (full screen). No new keys; the pill reuses `descPageOfPages` |
| Tests | `test/features/viewer/domain/default_page_layout_test.dart`; Home test: no Continue card and no progress when off; sync test: `auto` is accepted |
| `docs/features.md`, `CHANGELOG.md` | Describe the four settings |

No new package, no native change.

## Security impact

Storage only: when Remember position is off, the app writes **less** (no last page).
Nothing is deleted. No network, permission or dependency change.

## Checks after the change

`dart format .`, `flutter analyze` (0 issues), `flutter test`, then on a dev build: each
setting on and off, a new file with each default layout, a large file, Remember position
off then on again (old pages come back), the pill in full screen by hand and with
auto-scroll.
