# Plan — New Library home, clearer Find bar, and grid Page tools sheet

**Status:** completed

## Background

We made a design canvas with three directions (A · Manuscript, B · Expressive, C · Index).
The user picked:

- **Library (Home):** direction A.
- **Reader find:** direction C.
- **Page tools sheet:** direction A.

The new Library also needs data the app does not show today: a picture of the first page
(a thumbnail) and how far the user has read (progress).

## What the issue is

1. **Home is a plain list.** Each row shows only a PDF icon, the file name, and the page count.
   The user cannot see what a file looks like or how far they have read. Getting back to the
   last book takes a search through the list.
2. **The search options are hidden.** Sound-alike (phonetic), joined words (Sandhi), exact match,
   and ignore accents are in a `tune` pop-up menu, so most people never find them. The user
   also cannot see *where* in the document the matches are.
3. **Page tools is a long list.** 11 tiles, each with two lines, all one style. It is slow to
   scan, and it never says the main promise: the original file is never changed.

## What data we already have (no database change needed)

| Need | Where it is today |
|---|---|
| Page count | `recent_files.page_count` (`RecentFile.pageCount`) |
| Last page read | `reading_positions.last_page`, same `fingerprint` key |
| Progress % | `last_page / page_count` — worked out, not stored |
| First-page picture | **Not stored.** This is the one truly new piece. |

## The plan for the fix

### Part 1 — Library home (direction A)

1. **Progress in the recents data.** `RecentFilesDao.list()` joins `reading_positions` on
   `fingerprint` (a LEFT JOIN, so files never read still show). `RecentFile` gets a new
   nullable `lastPage` field and a `progress` getter (0–1, or null when unknown). There is no
   schema change and no migration.
2. **Thumbnail cache (new).** `lib/features/viewer/data/thumbnail_cache.dart`:
   - When the viewer has a document open, it renders **page 1** with `pdfrx` at about 240 px
     wide and saves a PNG to the app's private cache: `<cache>/thumbnails/<fingerprint>.png`.
     It does this once per fingerprint, and only after the first page is on screen, so opening
     the file is not slowed down.
   - It **skips password-protected PDFs**, so a picture of decrypted content is never written
     to disk.
   - It **deletes** a file's thumbnail when the file is removed from recents, when recents are
     cleared, and when Storage & Privacy clears the cache. On Home load it also removes any
     thumbnail whose file is no longer in recents (the list trims itself to a limit).
   - If anything fails, the card shows a plain page placeholder. It never shows an error and
     never crashes (hard rule 4).
3. **New Home layout** (`home_screen.dart`, split into small widgets under
   `lib/features/viewer/presentation/widgets/`):
   - **Header:** app name (and the existing Settings button).
   - **Continue card:** the most recently opened file that has a saved page. It shows the
     thumbnail, title, "Page 7 of 19", a progress bar, a **Resume** button, and a **Listen**
     button (opens the reader at that page and starts read-aloud). Listen follows "never a dead
     button": for a scanned PDF, or when no TTS voice is ready, the reader shows its normal
     notice or install sheet instead of failing silently.
   - **"On your shelf" row:** a horizontal row of the other recent files, as page covers with
     "170 pages · 12%". Long-press opens a small menu: *Remove from recents* and *Send to nearby
     phone* (these replace today's ✕ button and selection mode on Home).
   - **"See all" link:** opens the full recent-files list (today's list, now with thumbnails
     and progress). Multi-select and *Send to nearby phone* stay there unchanged.
   - **Open PDF** button: stays as the main action.
   - **Empty state:** unchanged when there are no recent files.
   - **Colours come from the theme** (`ColorScheme` + `AppColors`), so light, dark, sepia,
     OLED, and the user's own accent colour all keep working. Direction A's warm paper look is
     what you get in Sepia, or in Light with a red accent. Nothing is hard-coded.
4. **Landscape and tablets:** the Continue card sits beside the shelf instead of above it.

### Part 2 — Reader Find (direction C)

1. **Option chips, always visible.** Under the search field, a row of chips that scrolls
   sideways: **Sound-alike** (`phonetic`), **Joined words** (`sandhi`), **Exact** (`strict`),
   and **Ignore accents** (`ignoreAccents`). They change the same `SearchOptions` as today.
   The `tune` pop-up menu is removed. Each chip has a tooltip with the existing longer
   description.
2. **Match ruler (new widget).** `search_match_ruler.dart` is a thin bar at the bottom of the
   reader while Find is open. It shows one tick per page that has a match (from
   `SearchState.hits`), a mark for the current page, and grows while the search runs. Tapping
   near a tick jumps to the nearest match. It has a screen-reader label such as
   "Matches on 6 pages".
3. **Current match vs other matches.** I will check `search_highlight_painter.dart`. If it does
   not already draw the current match differently, the current match gets a solid fill and the
   others an underline-style mark.
4. **Style:** C's layout and behaviour, drawn with the app's theme colours and fonts. I will
   *not* add C's monospace font. Mixing C's Swiss look into an A-style app would feel like two
   different apps (see "Honest notes").

### Part 3 — Page tools sheet (direction A)

1. **Banner at the top:** "Your original stays untouched. Every tool saves a new copy."
2. **Grouped 4-column grid** of icon tiles instead of the long list. The same 11 tools and the
   same actions:
   - **Arrange:** Organize pages, Split, Batch operations
   - **Combine & shrink:** Merge, Compress, N-up, Booklet
   - **Protect & mark:** Lock (protect), Remove password, Watermark, Trim margins
3. Each tile's existing `desc…` text becomes its tooltip and screen-reader hint, so no
   information is lost. A tile label may wrap to 2 lines. This matters for Malayalam and
   Sanskrit.
4. No tool's behaviour changes, and nothing moves in or out of the sheet. Sign, Print and
   Extract stay where they are today.

### Localization

New keys go into `app_en.arb`, `app_ml.arb` and `app_sa.arb`, with `@` descriptions in English
and real translations (Sanskrit per the language pack glossary). Examples: continue-card title,
Resume, Listen, "See all", shelf title, progress ("{percent}% read"), the 3 tool group titles,
the "original untouched" banner, the ruler's screen-reader label, and the short chip labels.
Labels stay within 20 (en) / 22 (ml, sa) characters. I will flag any translation I am unsure of
for native review in the change log.

## Files to change

**New**
- `lib/features/viewer/data/thumbnail_cache.dart`
- `lib/features/viewer/presentation/widgets/continue_reading_card.dart`
- `lib/features/viewer/presentation/widgets/recent_shelf.dart`
- `lib/features/viewer/presentation/widgets/recent_thumbnail.dart`
- `lib/features/viewer/presentation/all_recents_screen.dart` (the "See all" list)
- `lib/features/reading/presentation/widgets/search_match_ruler.dart`
- `test/features/viewer/data/thumbnail_cache_test.dart`
- `test/features/reading/presentation/widgets/search_match_ruler_test.dart`
- `test/features/page_ops/presentation/page_ops_sheet_test.dart`

**Changed**
- `lib/features/viewer/domain/recent_file.dart` — `lastPage`, `progress`
- `lib/features/viewer/data/recent_files_dao.dart` — LEFT JOIN on `reading_positions`
- `lib/features/viewer/data/pdf_repository.dart` — remove the thumbnail when a recent is removed or cleared
- `lib/features/viewer/presentation/providers.dart` — thumbnail cache provider
- `lib/features/viewer/presentation/home_screen.dart` — new layout
- `lib/features/viewer/presentation/viewer_screen.dart` — save the thumbnail after the first page shows; a start-read-aloud option for Listen; host the match ruler
- `lib/app/routing/app_router.dart` — "See all" route; viewer "start listening" flag
- `lib/features/reading/presentation/widgets/reader_search_bar.dart` — chips replace the pop-up menu
- `lib/features/reading/presentation/widgets/search_highlight_painter.dart` — only if step 2.3 needs it
- `lib/features/page_ops/presentation/page_ops_sheet.dart` — banner + grouped grid
- `lib/features/settings/presentation/storage_settings_screen.dart` — cache cleanup also clears thumbnails
- `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` (+ `flutter gen-l10n`)
- `test/features/viewer/data/recent_files_dao_test.dart` — join and progress
- `test/features/viewer/presentation/home_screen_test.dart` — new layout
- `docs/features.md`, `CHANGELOG.md`

## Security impact

The thumbnails are pictures of page 1, so they are document content saved on disk. Mitigations:
they are kept only in the app's private cache (never shared storage), are never made for
password-protected PDFs, are deleted with their recent entry and by cache cleanup, and are never
logged. There are no new permissions, no network use, and no new packages. `docs/security.md`
gets a short line on this.

## Out of scope (ask first if wanted)

- Design A's bottom navigation bar (Library / Bookmarks / Tools / More). Those app-wide screens
  do not exist yet.
- Search on Home.
- Design A's serif heading font (Fraunces). It would be a new bundled font (OFL licence) and does
  not cover Malayalam or Devanagari.
- Language labels on cards such as "Sanskrit" (this would need the script stored per file — a
  schema change).
- The read-aloud player redesign shown in A's Reader screen.

## Honest notes

- Mixing directions is fine for **features**, but the **look** must be one system. The plan
  keeps A's look for everything and uses C only for Find's behaviour.
- The thumbnail cache is the riskiest part (disk use, privacy, clean-up). It is kept small and
  private, and every failure falls back to a placeholder.

## Test plan

- `flutter analyze` (0 warnings), `flutter test` (all pass, including l10n parity and label length).
- New and updated unit and widget tests as listed above.
- Manual check on the phone in English, Malayalam and Sanskrit, in light, dark and sepia,
  portrait and landscape: Continue card, shelf long-press, See all, Listen on a scanned PDF,
  Find chips and ruler, the Page tools grid.
