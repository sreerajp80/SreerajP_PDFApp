# Change log — New Library home, clearer Find bar, and grid Page tools sheet

Implements plan: [plans/20261202_212451_library_find_tools_redesign.md](../plans/20261202_212451_library_find_tools_redesign.md)

## Summary

From the design canvas, the user picked direction A for the Library (Home) and the Page tools
sheet, and direction C for Find. All three are built with the app's theme colours and fonts, so
light, dark, sepia, OLED and the user's own accent keep working.

## What changed

### 1. Progress in the recents data (no database change)

- `lib/features/viewer/domain/recent_file.dart` — new nullable `lastPage`, plus `progress` (0–1)
  and `progressPercent` getters. `toRow()` leaves `last_page` out, because it is not a column of
  `recent_files`.
- `lib/features/viewer/data/recent_files_dao.dart` — `list()` now LEFT JOINs `reading_positions`
  on `fingerprint`, so each entry carries its saved page. Files never read still show.

### 2. Thumbnail cache (new)

- `lib/features/viewer/data/thumbnail_cache.dart` — renders page 1 at 240 px wide with `pdfrx`
  and saves `thumbnails/<fingerprint>.png` in the app's private temp folder. It writes to a
  `.part` file and then renames it, so a half-written picture is never shown. It also has
  `remove`, `clear`, and `removeAllExcept` (the orphan sweep). Every failure just means "no
  thumbnail". File names are made safe (only letters and digits, other characters become `_`).
- `lib/features/viewer/data/pdf_repository.dart` — `removeRecent` and `clearRecents` also remove
  thumbnails. `recents()` sweeps thumbnails whose file is no longer listed.
- `lib/features/viewer/presentation/providers.dart` — `thumbnailCacheProvider`, and
  `recentThumbnailProvider` (per fingerprint, refreshed with the recents list).
- `lib/features/viewer/presentation/viewer_screen.dart` — saves the thumbnail 0.8 s after the
  document is ready. It is **skipped when a password was asked for**.

### 3. Library home and "See all"

- `lib/features/viewer/presentation/home_screen.dart` — rewritten as the Library:
  - a Continue reading card for the newest file with a saved page;
  - an "On your shelf" row of the other files (up to 12) with a See all link;
  - Open PDF;
  - card beside shelf from 640 px wide.
- New widgets in `lib/features/viewer/presentation/widgets/`: `continue_reading_card.dart`,
  `recent_shelf.dart`, `recent_thumbnail.dart`, `recent_file_opener.dart`. The last one is a mixin
  that both screens share: the busy guard, error snack bars, the reopen-failed dialog, Listen, and
  the long-press actions sheet (Send to nearby phone / Remove).
- `lib/features/viewer/presentation/all_recents_screen.dart` (new) — the full list with
  thumbnails and progress. The remove button and the multi-select "Send to nearby phone" moved
  here from Home.
- `lib/app/routing/app_router.dart` — new `recents` route (`/recents`). The viewer route reads
  `listen=1`, which sets `ViewerScreen.startListening`.
- Viewer: once the text check is done, Listen either starts reading the saved page aloud, or shows
  the same "no usable text" message as the reader's own read-aloud button (never a dead button).

### 4. Find (direction C)

- `lib/features/reading/presentation/widgets/reader_search_bar.dart` — the `tune` pop-up menu is
  replaced by four always-visible `FilterChip`s: Sound-alike, Joined words, Exact, and Ignore
  accents. Each chip's tooltip is the existing longer description.
- `lib/features/reading/presentation/widgets/search_match_ruler.dart` (new) — a 44 px bar shown
  under the page while Find is open. It has a tick per page with matches and a mark for the
  current page. A tap jumps to the nearest page with a match. The screen-reader label is
  "Matches on N pages".
- `search_highlight_painter.dart` was **not changed**: it already draws the current match in a
  different colour from the other matches (plan step 2.3 said "only if needed").

### 5. Page tools sheet (direction A)

- `lib/features/page_ops/presentation/page_ops_sheet.dart` — the sheet now has:
  - a header with the file name and page count;
  - the "original stays untouched" banner;
  - the same 11 tools in a grid, in 3 groups (Arrange pages, Combine & shrink, Protect & mark).
  It is 4 tiles to a row on a phone (more on wide screens), and labels wrap to 2 lines. Each
  tile's old subtitle is now its tooltip and screen-reader hint. No tool's action changed.

### 6. Localization

- 15 new keys in `app_en.arb`, `app_ml.arb` and `app_sa.arb` (with `@` descriptions), then
  `flutter gen-l10n`. Resume uses the glossary forms (`पुनरारभ्यताम्` / `പുനരാരംഭിക്കുക`).
- **Please have a native reader check these translations** (I am not fully sure of them):
  - `titleOnYourShelf` — ml `പുസ്തകത്തട്ടിൽ`, sa `ग्रन्थफलकम्` (a "bookshelf" image; may sound unusual)
  - `labelContinueReading` — sa `पठनानुवर्तनम्`
  - `labelGroupCombine` — sa `संयोजनं संक्षेपणं च`; `labelGroupProtect` — sa `रक्षणम् अङ्कनं च`
  - `labelSearchChipExact` — sa `यथावत्`; `labelSearchChipNoAccents` — ml `സ്വരചിഹ്നം വേണ്ട`, sa `स्वरचिह्नोपेक्षा`
  - `descOriginalUntouched` — the ml and sa sentences

### 7. Docs

- `docs/features.md` — Library, See all, thumbnails, Find chips and ruler, Page tools sheet.
- `docs/security.md` — new data inventory row for first-page thumbnails.
- `CHANGELOG.md` — three Unreleased entries.

## Differences from the plan

- `lib/features/settings/presentation/storage_settings_screen.dart` was **not changed**.
  "Clear recent files" calls `clearRecents()`, which now removes thumbnails. The cache cleaner and
  "Delete all data" already empty the whole temp folder, which holds `thumbnails/`.
- The "See all" tests sit in `test/features/viewer/presentation/home_screen_test.dart` (a second
  group) instead of a new file.
- `test/features/reading/presentation/reader_search_bar_test.dart` now places the bar at the top
  of the body, as the reader does, instead of inside a fixed-height `AppBar`. The new chip row
  made the old setup clip the buttons. The real reader never puts the bar in an app bar, because
  that clips tall Malayalam text.

## Tests

- New: `thumbnail_cache_test.dart` (8), `search_match_ruler_test.dart` (6),
  `page_ops_sheet_test.dart` (3).
- Updated: `recent_files_dao_test.dart` (+5 progress and join tests), `home_screen_test.dart`
  (Library and See all, 16 tests), `reader_search_bar_test.dart` (chips, +2 tests).
- `dart format` check clean, `flutter analyze` 0 issues, `flutter test` **723 passed**.
- Checked locally, as CI does: the generated localizations match the ARB files, the Sanskrit
  Hindi-marker gate passes, and there is no HTTP or web-socket client.

## Security impact

Thumbnails are document content written to disk. They stay in the private app cache, are never
made for password-protected PDFs, are removed by every clear path, and are never logged. There
are no new permissions, no network use, and no new packages.

## Not yet done

- No manual check on a phone yet (light, dark and sepia; portrait and landscape; ml and sa).
