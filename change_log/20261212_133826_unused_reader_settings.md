# Change log: Make four unused Reader settings work

Implements plan: [plans/20261212_133335_unused_reader_settings.md](../plans/20261212_133335_unused_reader_settings.md)

## What changed

Four Reader settings were saved but never used by the reader. They now work:

1. **Invert PDF Colors.** The reader starts with night colours when this is on. The menu
   switch in the reader still changes only the open file.
2. **Default Page Layout** (`auto` / `continuous` / `single_page`). A file with no saved
   view mode opens in this layout. A saved per-file view mode still wins, and very large
   files still open in Single page.
3. **Remember position.** Read once when a file opens. When off:
   - the saved page is not used (the file opens at page 1) and nothing is saved,
   - the recent files list leaves out the saved page (`RecentFile.withoutPosition`), so
     Home and See all show no Continue reading card and no "% read",
   - saved pages stay in the database. The recents provider watches the setting, so
     turning it back on brings them back at once.
4. **Page indicator.** Controls a new "Page x of y" pill at the top of the full-screen
   reader. It shows while the page moves by hand and, during auto-scroll, when the page
   number changes. It fades 1.5 seconds after the last move. If pdfrx reports a move
   while it is laying out, the pill waits for the end of the frame before it redraws.

Also:

- Device sync now accepts `auto` for the default page layout.
- The setting texts are honest now. In all three languages:
  - `descSaveLastPositionSubtitle` no longer promises the zoom level is remembered,
  - `descShowPageIndicatorSubtitle` says the page number shows in full screen.

## Files

New:

- `lib/features/viewer/domain/default_page_layout.dart` — `defaultViewModeFor`.
- `lib/features/viewer/presentation/widgets/page_number_pill.dart` — `PageNumberPill`.
- `test/features/viewer/domain/default_page_layout_test.dart`
- `test/features/viewer/presentation/recent_files_provider_test.dart` — on/off, turning it
  back on, `withoutPosition`.
- `test/features/nearby_transfer/domain/synced_setting_test.dart`

Changed:

- `lib/features/viewer/presentation/viewer_screen.dart` — reads the four settings and adds
  the full-screen page pill.
- `lib/features/viewer/presentation/providers.dart` — `RecentFilesNotifier` drops saved
  pages when Remember position is off.
- `lib/features/viewer/domain/recent_file.dart` — `withoutPosition()`.
- `lib/features/nearby_transfer/domain/synced_setting.dart` — accept `auto`.
- `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` (and the generated files).
- `docs/features.md`, `CHANGELOG.md`.

## Differences from the plan

- `home_screen.dart`, `all_recents_screen.dart` and `recent_shelf.dart` did not need
  changes. Leaving the saved page out in the recents provider removes the Continue reading
  card and the progress in one place.
- The Home check is a provider test instead of a Home widget test, because the Home tests
  replace the recents provider with a fake.

## Things to know

- Every opened file gets a saved view mode (it is saved with the page). So a new Default
  Page Layout applies to files not opened before. Files already opened keep their own
  layout.
- With Remember position off, a layout picked in the ⋮ menu is not kept for next time
  either, because it is saved together with the page.

## Security impact

Storage only: with Remember position off, the app writes less (no last page). Nothing is
deleted. No network, permission, platform or dependency change.

## Checks

- `dart format` — no changes needed.
- `flutter analyze` — no issues.
- `flutter test` — all 808 tests pass.
- Not done yet: a test on a real phone.

## Translations to review (native reader)

| Key | Malayalam | Sanskrit |
|---|---|---|
| `descSaveLastPositionSubtitle` | ഓരോ ഫയലും അവസാനം വായിച്ച പേജിൽ തുറക്കുക | प्रत्येकं सञ्चिका अन्तिमवारं पठिते पृष्ठे उद्घाट्यताम् |
| `descShowPageIndicatorSubtitle` | പൂർണ്ണ സ്ക്രീനിൽ പേജ് നമ്പർ കാണിക്കുക | पूर्णपटे पृष्ठसङ्ख्या दर्श्यताम् |
