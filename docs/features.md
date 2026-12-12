# Features — Folio

This document is the complete catalog of what the app does today: every screen, every
PDF operation, and every system integration it offers. Read it before adding or changing
a feature, so you know what already exists.

> Read first: [../CLAUDE.md](../CLAUDE.md) and [../AGENTS.md](../AGENTS.md) for the project rules,
> [architecture.md](architecture.md) for how the app is built, and
> [feature_analysis_and_roadmap.md](feature_analysis_and_roadmap.md) for what is planned next.

---

## 1. App Overview & Description

**Folio** (`pdfapp` / `in.sreerajp.pdfapp`) is an offline-first, open-source, privacy-focused Android application built with **Flutter** (3.50.0+) and **native Kotlin** (minSdk 26 / Android 8.0+). It serves as a comprehensive tool for viewing, navigating, searching, reading aloud (text-to-speech), selecting/copying text, annotating, reorganizing, watermarking, imposing (N-up and booklet), trimming, extracting data from, encrypting/decrypting, compressing, verifying digital signatures of, and printing PDF documents. Additionally, it functions as a system-wide PDF printer and content conversion hub for Android, allowing other applications to share images, plain text, or web content to be cleaned, saved, or printed as PDFs.

### Key Architectural Principles & Hard Rules

1. **100% Open Source Stack**: Core functionality relies exclusively on open-source libraries:
   - **Rendering**: `pdfrx` (pdfium, MIT license).
   - **Document Processing & Page Operations**: `PdfBox-Android` (Apache 2.0 license).
   - **Cryptography & Signatures**: Bouncy Castle (`org.bouncycastle`) & native `CertPathValidator`.
   - **Text-to-Speech**: `flutter_tts` (MIT license) & native Android TTS engine integration.
   - **Database**: `sqflite` (MIT license) in SQLite WAL mode.
   - **Unicode & Script Normalization**: `unorm_dart` (MIT license) & `characters`.
   - **Navigation**: `go_router` (BSD license).
   - **Settings Storage**: `shared_preferences` (BSD license).
   - **App Version Info**: `package_info_plus` (BSD license), shown on the About screen.
   - **Hashing**: `crypto` (BSD license), used for SHA-256 document fingerprinting.
   - **Logging**: `logger` (MIT license).
   - **State Management**: `flutter_riverpod` (MIT license), used throughout the app's screens and services.
   - **File Paths**: `path_provider` (BSD license), used to locate app-local output and cache folders for generated files.
   - **Locale-Sensitive Formatting**: `intl` (BSD license), used for date and file-size formatting and localizations.
   - **Localization Framework**: `flutter_localizations` (Flutter SDK), backing the dual-language (English/Malayalam) UI.
   - **Bundled Fonts**: Open-source Malayalam and multilingual fonts (`Manjari`, `Anek Malayalam`, `Noto Sans Malayalam`).
   *Commercial or proprietary SDKs (e.g., Syncfusion, PSPDFKit, Apryse) are strictly forbidden.*
2. **Offline-First, No Internet & Zero Telemetry**: Fully functional without network access. The app never contacts an internet server and collects zero user data or telemetry. `android.permission.INTERNET` is declared only for Device sync (§2.10), which works phone-to-phone on the local WiFi. Local cryptographic signature verification is performed entirely offline using bundled and user-imported trust stores.
3. **Scoped Storage & SAF URI Persistence**: Files are accessed strictly via system file pickers (Storage Access Framework — `ACTION_OPEN_DOCUMENT`) and Android share/view intents (`ACTION_VIEW`, `ACTION_SEND`, `ACTION_SEND_MULTIPLE`). No broad storage permissions (`READ_EXTERNAL_STORAGE` / `MANAGE_EXTERNAL_STORAGE`) are requested. Persistable URI permissions (`takePersistableUriPermission`) are maintained so recently opened documents remain accessible across app reboots. Files opened through "Open with" usually get only short access from the sending app, which ends when this app closes; the app keeps lasting access when the sender allows it, and never replaces a still-working saved link with a short one. Stale, moved, or no-longer-accessible files open a dialog that explains why and offers "Find file" (the system picker, started near the old file) or "Remove".
4. **Copy-on-Write Operations**: Every page modification or document operation (merge, split, reorder, rotate, delete, watermark, N-up, booklet, trim margins, compress, encrypt, decrypt, export annotations, print/save) generates a **new output file**. Original PDF files are **never** overwritten in place. Each new file is named after the original, plus a short English word for the tool and the local date and time, for example `Invoice_merged_20261115_143205.pdf` (`OutputFileName`, `lib/core/files/`). Split pages are named `Invoice_page_01.pdf` onward. The original's name is kept as it is, Malayalam included; only unsafe characters are replaced.
5. **Never Crash on Bad Input**: Corrupt, truncated, empty, or password-protected files trigger clear, friendly error UI instead of app crashes.
6. **Never a Dead Button**: Shared components (e.g., TTS speech engines, system print services) report their operational state and provide clear setup or fallback paths when unavailable.
7. **OCR Out of Scope & Graceful Degradation**: Scanned (image-only) PDFs without a text layer degrade gracefully by showing a clear notice (`TextQualityNotice`) and safely disabling text-dependent features (search, copy, text extraction, TTS).
8. **Dual-Language UI (i18n / l10n)**: Native UI localization supporting both **English (`en`)** and **Malayalam (`ml`)**.

---

## 2. Exhaustive Feature Catalog

### 2.1 PDF Viewing & Navigation Engine

- **High-Performance Rendering**: Fast, crisp PDF page rendering powered by native pdfium (`pdfrx`).
- **Flexible Viewing & Fit Modes**:
  - Viewing Modes: Single Page view, Continuous Vertical Scrolling, Book view (two pages side by side), and Auto mode (adapts dynamically between single/continuous and dual-page book view based on screen width and foldable state).
  - Page Fit Modes: Fit-to-Width and Fit-to-Page display options.
- **Foldable & Dual-Screen Support**: Adaptive dual-page book view on wide screens and foldable devices with display hinge gap spacing.
- **Reading Velocity & Time Estimates**: Real-time reading speed tracking (words per minute and seconds per page) calculating remaining reading time for the active chapter (derived from the document outline) and the total document. Configurable via Reader Settings.
- **Thumbnail Grid Navigation**: Tap-to-jump thumbnail grid panel for quickly scanning and jumping to any page, separate from the page-viewing modes.
- **Smooth Pinch-to-Zoom & Scale Preservation**: Interactive gesture transformation with zoom scale preservation across device orientation changes and window resizes. A "Reset Zoom" control returns the page to its default scale.
- **Full Screen & Auto-Scroll**: The Full screen button in the reader's bottom bar (next to Reset zoom) hides the app bar, the bottom bar and the Android system bars (Back or the Exit button leaves). A floating strip has Play/Pause, slower (−), the speed level (1–10, saved for next time), faster (+) and Exit; a single tap shows or hides it, and it hides itself while playing. Gestures: two-finger tap plays or pauses; in the normal reader, a two-finger tap goes to full screen and starts auto-scroll at once (it never zooms; it does nothing while search, annotate or read aloud is open); one-finger double tap on the top half is faster, on the bottom half slower (a short "Speed N" label confirms it). A finger on the page holds the movement until it lifts, pinch zoom still works, and scrolling stops by itself at the end of the document. The screen stays on only while playing. In the Single page (side-to-side) view, Play (or a two-finger tap) explains that auto-scroll needs the Continuous or Two pages view.
- **Reader toolbar**: The app bar has Search, Read aloud, View mode and the ⋮ menu. Annotate is the first item in the ⋮ menu (its pencil icon is filled while annotate mode is on; choose it again or press Back to leave).
- **Double-Tap Zoom**: In the normal reader, a double tap zooms as set in Reader Settings: Fit to Width, or Zoom to 200% centred on the tapped spot (zoom 2.0, the same scale "Reset zoom" calls 100%). A second double tap goes back to the zoom you had before. Only a one-finger double tap zooms. Off in annotate mode; in full screen, double tap changes the auto-scroll speed instead.
- **Large File Safeguard**: Very large PDFs automatically open in single-page mode (rather than continuous scroll) with an on-screen warning, to keep rendering smooth.
- **Invert Colors Toggle**: Option to invert page colors for comfortable night reading, separate from reading themes.
- **Document Outline / Table of Contents (TOC)**: Drawer navigation parsing document bookmark hierarchies for direct section jumping.
- **Direct Page Navigation**: Page jump bottom sheet featuring exact page number input and interactive page slider.
- **Back button and back gesture**: Back first closes what is open on top, then leaves. In the reader: the keyboard, then the search bar, then annotate mode, and only then the PDF. The Contents panel closes first on its own. Screens with unsaved work never lose it to one back press: the Organize pages screen clears a page selection first and asks "Discard changes?" when pages were moved, turned or removed; the signature pad asks when something is drawn. "Keep editing" is the default answer. The signature pad's drawing area stays clear of the side strips that Android uses for the back gesture, so a pen stroke near the edge is never taken as "back".
- **Password-Protected PDF Support**: On-demand password dialog for opening encrypted documents with full password validation and retry handling.
- **Document Content Fingerprinting**: Unique SHA-256 content fingerprinting (`size:sha256`) ensuring document identity, annotations, bookmarks, and reading positions persist across file renaming or path relocation.
- **Reading Position Persistence**: Automatically saves and restores last-read page number and viewing mode per document in a local SQLite database (`reading_positions` table).
- **Library (Home)**: a **Continue reading** card for the newest file with a saved page: a picture of its first page, its name, "Page 7 of 19 · 37% read", a progress bar, **Resume** (open at the saved page) and **Listen** (open and start reading aloud; for a PDF with no usable text the reader explains why, as its own read-aloud button does). Below it, **On your shelf**: the other recent files as page covers with page count and progress. Long-press a card for **Share**, **Send to nearby phone** and **Remove**. On a wide screen the card sits beside the shelf. Progress comes from the saved reading page and the page count; nothing new is stored.
- **Recent files list ("See all")**: every recent file with its first-page picture, page count and progress. One-tap reopening, a remove button per file, long-press to select files to send to a nearby phone, bulk history clearing in Storage Settings, and a "Find file" recovery dialog for files that can no longer be reopened. Rows are not pre-checked or marked: whether a file can still be opened is found out on tap, and a file that cannot be opened (deleted, replaced, or reached through a short-term link from another app) shows the recovery dialog with "Find file" and "Remove". Keeps the 30 most recently opened files.
- **First-page pictures (thumbnails)**: made once per file, a short moment after the reader shows the first page, and saved as a small PNG in the app's private temporary folder (`thumbnails/`). Never made for password-protected PDFs. Removed with the recent entry, by "Clear recent files", by the cache cleaner and by "Delete all data"; thumbnails of files that dropped off the list are swept when Home loads. If a picture is missing, a plain page placeholder shows instead.
- **Share to other apps**: **Share** in the viewer menu (the open PDF) and in a recent file's long-press sheet opens the Android share sheet, so the PDF can go to WhatsApp, mail, Files, Drive and so on. The file goes exactly as it is stored: anything inside the PDF goes with it, but the app's own overlay notes (kept in the app database) are not added; use Export / Flatten annotations first to include them. The other app sees the real file name (Malayalam and Sanskrit letters kept; characters not allowed in file names become `_`), not the cache name. A recent file is read again from storage; if it was moved, deleted or access ended, a short message says it could not be shared. The shared copy sits in the app's private cache (`shared/`), is handed over with a one-time read grant, and is removed at the next share or at startup after 24 hours.
- **One entry per file**: when a file is changed by another app (same name, same place) and opened again, the Recent list shows it once, and it opens on page 1. The app matches entries by the file's place in shared storage (read from the opened file, no permission needed) or by the same link. Limits: files shared as streams (mail, chat apps) have no place to compare, so the same file shared again by a different route can still show twice; entries saved before this change are not merged automatically.

### 2.2 Search, Indic Phonetic & Sandhi Engine, and Text-to-Speech (TTS)

- **On-Page Full-Text Search**: Real-time keyword search with match counting, next/previous match navigation, and bright match highlighting on rendered pages. Highlights use the theme and accent colours, made darker or lighter when needed so they stand out on the page (also in night mode); the current match has a solid border. The view moves to each match itself (including the first one as soon as it is found) and keeps the reader's zoom; the keyboard is put away while stepping through matches.
- **Select & Copy Text**: Native text selection on rendered pages wherever a real text layer exists, allowing users to select and copy passages. Automatically disabled when the page has no usable text layer, and disabled during active annotation drawing.
- **Indic Phonetic & Sandhi-Aware Search (Malayalam & Devanagari/Sanskrit)**:
  - **Sandhi Compound Joining & Splitting Engine**: Rule-based Sandhi compound transformation supporting Vowel Sandhi (Savarna Deergha, Guna, Vriddhi, Yan, Ayadi, Poorvaroopa with Avagraha `ഽ`/`ऽ`), Consonant Sandhi (Jashthva, Anunasika, Schutva, Parasavarna), Visarga Sandhi (Ruthva, Sathva, Uthva, Lopa), and Malayalam Dravidian Sandhi (Agama, Dvitva, Lopa, Adesha). Multi-word queries automatically match joined compounds and vice versa.
  - **Indic Phonetic Sound-Alike Engine**: Unifies Anusvara (`ം`/`ं`) and class nasal conjuncts (e.g. `സംഗീതം` / `സങ്ഗീതം`, `गंगा` / `गङ्गा`, `संत` / `സന്ത`), chillu and virama/halant forms, NTA ligatures (`ന്റ` vs `ൻറ` vs `ൻറ്റ`), Samvruthokaram endings (`്` vs `ു` vs `ു്`), and Sanskrit repha gemination (`धर्म्म` / `धर्म`, `ര്മ്മ` / `ർമ`).
  - **Unicode NFC Normalization**: Standardizes Unicode representations via `unorm_dart`.
  - **Chillu Unification**: Folds traditional multi-character `consonant + virama + ZWJ` sequences into single atomic chillu characters (`ണ`+virama+ZWJ -> `ൺ`, `ന`+virama+ZWJ -> `ൻ`, `ര`+virama+ZWJ -> `ർ`, `ല`+virama+ZWJ -> `ൽ`, `ള`+virama+ZWJ -> `ൾ`, `ക`+virama+ZWJ -> `ൿ`).
  - **Joiner-Ignorable Matching**: Strips zero-width joiners (`ZWJ` `U+200D`) and zero-width non-joiners (`ZWNJ` `U+200C`) from comparison keys by default so users need not type invisible characters.
  - **Strict Joiner Mode Option**: Configurable toggle allowing users to require exact ZWJ/ZWNJ joiner matching when needed.
  - **Option chips in the Find bar**: **Sound-alike** (phonetic), **Joined words** (Sandhi), **Exact** (strict) and **Ignore accents** are always on show as chips under the search field (the row scrolls sideways for long Malayalam and Sanskrit labels); each chip's tooltip explains it.
  - **Match ruler**: while Find is open, a thin bar at the bottom shows one tick for every page with a match and a mark for the page on screen, growing as the search runs. Tapping it goes to the nearest page with a match. Screen readers hear "Matches on N pages".
  - **Grapheme-Cluster Alignment**: Aligns matches strictly along grapheme boundaries using the `characters` package, preventing highlights from slicing letters or vowel signs.
  - **Sanskrit Cantillation Accent Stripping (opt-in)**: Folds Vedic and Devanagari cantillation/tone accents so queries typed without accents match accented Sanskrit text in both Devanagari and Malayalam scripts.
- **Search Options Menu**: In-search settings menu with direct checkboxes for "Sandhi search", "Phonetic matching", "Strict spelling", and "Ignore Accents".
- **Malayalam Input Helper & Virtual Keypad**:
  - Live Manglish-to-Malayalam phonetic transliteration suggestions displayed directly above the search bar.
  - Expandable 3-tab virtual Malayalam keypad (Vowels, Consonants, Signs & Chillu) providing complete Malayalam input even without a native Indic system keyboard.
- **Word Spacing Repair**: Page text is read from PDFium's raw characters and boxes (`TextLayoutRepair`). Spaces that PDFium places inside a word, or drops after a word-final virama (`്` / `्`), are fixed from where each character sits on the page. This makes search, copy and read-aloud work on PDFs made by LibreOffice (99.3% of words right on a 41-page Malayalam test book, up from about 85%).
- **Text Quality Inspector & Notice**: Automatically inspects extracted page text for missing or garbled `ToUnicode` maps, displaying a friendly info banner (`TextQualityNotice`) and disabling text operations safely when text layer is absent or corrupted. It also spots text that is probably not proper Unicode — Indic letters stored in drawing order (a vowel sign before its consonant) or an old font mapped onto Latin-1 symbols (Kruti Dev / ML-TT style). For such PDFs search, copy and read-aloud stay on, but a warning banner and a warning icon in the search bar say that matches may be missing or wrong.
- **Text-to-Speech (TTS) & Playback Controls**:
  - Reads PDF text aloud in English (`en-US`) and Malayalam (`ml-IN`) via `flutter_tts` and native Android TTS.
  - Fine-grained playback controls in TTS Settings: Speech Rate slider (0.5x to 2.0x), Pitch slider (0.5x to 2.0x), Sentence Pause slider (0.0s to 2.0s), and Auto-Scroll toggle.
  - Speed button in the reader's read-aloud bar: each tap steps 0.75x → 1x → 1.25x → 1.5x → 2x. The speed is saved and applies from the next sentence. 1.0x is normal speed (the Android plugin doubles the rate, so the engine halves it before sending).
  - Read aloud stops when the reader is closed, or when the read-aloud bar is turned off from the speaker icon.
  - Whole-document button in the read-aloud bar (saved setting, off by default): when on, reading goes on to the next page with text after each page ends, skipping blank or image-only pages. It stops at the end of the document ("Finished reading the document.") or on a page whose language has no voice (with the same message as for the first page). Switching it while reading takes effect at the end of the current page.
  - With **Scroll with speech** on, the reader turns to the page being read aloud.
  - Play after Pause resumes, repeating the sentence that was cut off, instead of starting the page again.
  - Page text is read in short pieces (cut at `.` `!` `?` `।` `॥` `|`, and any piece over about 200 characters — 100 for Malayalam — is cut at a space), so speed, Pause and Stop respond within a few seconds even for verse text with no punctuation.
  - No fallback to another language's voice: a Malayalam page needs the Malayalam voice switched on and installed, and a Sanskrit (Devanagari) page has no voice. In those cases a message says why (with a Settings action for Malayalam) instead of reading with the English voice.
  - Persistent Android media playback notification with play/pause and stop controls for background listening.
- **TTS Voice Installer Helper**: Automatically detects missing voice data (`LANG_MISSING_DATA` or `LANG_NOT_SUPPORTED`) and offers native Android intent options to install voices (engine voice installer, system TTS settings, or Google TTS store link).

### 2.3 Annotation Overlay & Markup System

- **Non-Destructive Storage**: Stores annotations locally in an SQLite database (`annotations` table) keyed by content fingerprint without altering original PDF files.
- **Text Markups**: Highlight, Underline, and Strikethrough with 7 customizable color presets (Yellow, Green, Blue, Red, Purple, Orange, Black).
- **Sticky Notes**: Coordinate-anchored note pins with an editable text body.
- **Freehand Drawing (Ink)**: Freehand drawing tool with customizable stroke color and smooth rendering.
- **Bookmarks Panel**: Page-level bookmarking with an interactive jump list and one-tap page bookmarking.
- **Eraser Tool**: Tap-to-remove tool for deleting individual markup or ink strokes from the overlay.
- **Clear All**: Single action (with confirmation dialog) that removes all overlay annotations on the current document.
- **Export / Flatten Annotations**: Flattens and burns all overlay annotations and bookmarks into real PDF annotation objects and document outline in a permanent new copy of the PDF using `PdfBox-Android`.

### 2.4 Page Operations & Document Reorganization (Copy-on-Write)

- **Page tools sheet**: the reader's Page tools open as a sheet that starts with the promise "Your original stays untouched. Every tool saves a new copy.", then the tools in a grid of icon tiles, four to a row on a phone, in three groups: **Arrange pages** (Organize, Split, Batch operations), **Combine & shrink** (Merge, Compress, N-up, Booklet) and **Protect & mark** (Protect, Remove password, Watermark, Trim margins). Each tile's longer description is its tooltip and screen-reader hint.

- **Visual Organize Pages Grid**: Interactive thumbnail grid screen allowing users to reorder pages via drag-and-drop, rotate pages (0°, 90°, 180°, 270°), or delete specific pages with an immediate "Undo" action. Supports multi-selection mode (select all, invert selection, bulk rotate, and bulk delete).
- **Custom Text Watermarks**: Add custom text watermarks to single pages or page ranges with configurable opacity, diagonal/horizontal rotation angle, font size, color presets, and optional repeating grid tiling. Watermark text can be in any script: Latin text is written as real PDF text; Malayalam, Sanskrit (Devanagari) and other scripts are shaped by Android's text engine with the bundled Noto fonts and placed as a sharp transparent image, so conjuncts and vowel signs join correctly and the page's own text layer is not disturbed. The default text and the preset words follow the app language.
- **N-Up Multi-Page Imposition**: Combine multiple pages onto a single sheet (2-in-1, 4-in-1, 6-in-1, 9-in-1 layouts) on A4 or US Letter sheets with customizable page borders, sheet orientation, and margin sliders.
- **Batch PDF Operations**: Execute batch operations across multiple SAF-picked PDF files (Batch Compress, Batch Watermark, Batch Encrypt/Protect, Batch Decrypt/Unlock, Batch Margin Trim, Batch Text Extraction, Batch Merge) with real-time step progress reporting.
- **Smart Margin Trim / Crop**: Auto-detects white space margins with live preview and trims unnecessary margins for improved reading on mobile screens.
- **Booklet Creator (Imposition)**: Formats document pages into printable saddle-stitch booklet order (e.g., 4-1, 2-3) with automatic 4-page rounding padding.
- **Merge PDFs**: Combine multiple selected PDF documents into a single unified PDF file.
- **Split PDF**: Split a multi-page PDF into separate single-page PDF files (one output file per page).
- **Compress PDF**: Best-effort size reduction that strips optional document metadata, unused objects, and XMP metadata without re-encoding media.
- **Encrypt PDF (Protect)**: Secure PDF files with user and owner passwords using standard AES-256 security.
- **Decrypt PDF (Unlock)**: Remove password protection by producing an unencrypted PDF copy.
- **Save or Share the Result**: Every operation produces a new file that can be saved directly to a user-selected folder via SAF or shared via the Android system share sheet.

> **Note:** Merge, Split, Organize Pages, Booklet, Trim, and Compress expect an unencrypted source file. For password-protected PDFs, run Decrypt (Unlock) first.

### 2.5 Data Extraction & Document Utilities

- **Text Extraction**: Extract plain text from page ranges or full document; copy to clipboard, share via Android share sheet, or save as a `.txt` file. The text comes from the same source as search, copy and read aloud (pdfium, with word spacing repaired), so Malayalam and Sanskrit read correctly; a hyphen that breaks a word at a line end is kept as '-', and stray control characters are dropped. Batch "Extract text" uses the same reader.
- **Image Extraction**: Extract all embedded PNG and JPEG images from selected page ranges into a target folder.
- **Interactive Form Fields Reader**: Parse and display interactive PDF form fields (text inputs, checkboxes, radio buttons, dropdown choice lists); copy field details to clipboard or share as a `.json` file.
- **Render Pages to Images**: Export page ranges as high-resolution PNG/JPEG images with a customizable DPI slider (100–300 DPI).
- **Document Metadata Inspector**: Detailed metadata modal displaying Title, Author, Subject, Keywords, Creator, Producer, Creation Date, Modification Date, Page Count, File Size, PDF Version, and Encryption state.

### 2.6 PDF Printer & Content Importer ("Print to PDF" / Share Hub)

- **Android System Printer Integration**: Streams PDF documents, specific page ranges, or extracted plain text to the native Android print spooler (`PrintManager`) for printing to hardware printers or saving as PDF.
- **N-Up Grid Printing**: Print 2, 4, 6, or 9 pages per sheet directly to hardware printers or Android Print Spooler.
- **Web Content Cleaner (Reader Mode)**: Offline cleaner for shared web pages and HTML text that strips headers, footers, navigation, sidebars, cookie notices, scripts, ads, and tracking parameters before printing or converting to PDF.
- **Images-to-PDF Converter**: Import single or multiple images (JPEG, PNG, up to 100 images per import) from file picker or share intents and convert them into a single formatted PDF document.
- **Text-to-PDF Converter**: Import shared or typed plain text and convert it into a multi-page PDF document with automatic line-wrapping, pagination, font metrics, and UTF-8 / Latin-1 validation.
- **Direct PDF Intent Viewer**: Opens PDF files shared directly from other apps (`ACTION_VIEW` and `ACTION_SEND` for `application/pdf`).
- **System Share & View Intent Filters**: Registered target for `ACTION_VIEW`, `ACTION_SEND` (PDFs, images, plain text), and `ACTION_SEND_MULTIPLE` (images).

### 2.7 Digital Signature Verification & Trust Store

- **Native Cryptographic Engine**: Kotlin platform-channel engine leveraging `PdfBox-Android`, Bouncy Castle (`org.bouncycastle`), and Java `CertPathValidator`.
- **Fact-Based Verification Checks**:
  - Cryptographic byte integrity validation (supporting SHA-1 for legacy `adbe.pkcs7.sha1` signatures, SHA-256 for fingerprints, and dynamic algorithm discovery).
  - Byte coverage scope evaluation (`coversWholeFile` vs incremental updates appended after signing).
  - Validity period verification (`notBefore` and `notAfter` timestamp checks).
  - Signer details extraction: Signer Name, Location, Contact Info, Signing Reason, and Signing Time.
  - Full X.509 Certificate Chain Details: Subject DN, Issuer DN, Serial Number, SHA-256 Fingerprint, Public Key Algorithm.
  - Offline certificate revocation checking from embedded signature data.
- **Visual Signature Badges & Stamp Overlay**:
  - On-page status overlay drawn directly over the PDF viewer's signature widgets.
  - Interactive touch overlay on signature stamps allowing one-tap opening of full signature details.
  - Dedicated Signatures Dashboard summarizing document signatures with overall verdict (weakest signature decides document status).
- **Bundled & Custom Trust Stores**:
  - **Bundled Trust Lists**: Bundled European Union Trusted Lists (EU EUTL) root certificates for offline validation.
  - **Custom Trust Store**: SQLite-backed certificate manager (`trust_store` table) supporting import of custom X.509 root/CA certificates (`.pem`, `.cer`, `.crt`, `.der`, up to 512 KB per file). Expired certificates remain visible with an expiration warning.
  - **Certificate Export**: Export individual certificates or export the full trust store as standard `.pem` bundles via SAF.

### 2.7a Sign a Document (Visible Signature, Copy-on-Write)

- **Entry point**: viewer menu → **Sign**. Opens the **My signatures** sheet, which states plainly that this adds a *picture* of a signature, not a digital (certificate) signature.
- **Draw new**: full-screen signature pad (black / blue / dark red ink, thin / medium / thick pen, Undo, Clear). Only the strokes are saved, as a PNG with a see-through background.
- **Import image**: picks a PNG, JPEG or WebP through the system picker (SAF, one-time read access). The picture is decoded as untrusted input (size limits, friendly error) and scaled to at most 1200 px. A **Remove background** switch (on by default) turns light paper see-through so only the ink stays; empty edges are trimmed.
- **Saved signatures list**: signatures are kept in app-private storage (`my_signatures/` + `saved_signatures` table, schema v5) for reuse, newest first, each with a delete button. Not backed up, not copied by Device sync, removed by "Delete all data".
- **Placement**: the page is shown with the signature as a box you drag to move and resize from its corner (the shape is kept, and the box always stays on the page). Page arrows move between pages; **Add here** places more copies. **Done** writes a new signed PDF and shows Open / Save / Share. The new file is named after the original plus `_signed_` and the local date and time, for example `EliteHub_Invoice_signed_20261115_143205.pdf` (unsafe characters replaced, long names shortened).
- **Rotated pages**: placement is measured on the page as shown and mapped through the crop box and `/Rotate`, so the signature lands where it was put and reads upright.
- **Existing digital signatures**: if the PDF already has digital signatures, a warning explains that the new copy will show them as broken (the original file is unchanged).
- **Locked PDFs**: the password is asked for when needed and dropped right after use.

### 2.8 Themes, Settings & System Integration

- **Appearance Customization**:
  - **Theme Modes**: Light, Dark, OLED Pitch-Black (`#000000` background for battery savings), and System Default.
  - **Custom Typography**: Dynamic app-wide font switching (`System Default`, `Manjari`, `Anek Malayalam`, `Noto Sans Malayalam`).
  - **Text Scaling**: App text scale presets (`Small`, `Default`, `Large`, `Larger`).
  - **Accent Color Picker**: Live preview chip, 8 preset swatches, interactive HSV color wheel with hue/saturation gesture control, brightness slider, and reset-to-default controls.
- **Comprehensive Settings Architecture (10 Dedicated Hubs)**:
  1. **Appearance**: Theme Mode, Typography, and Accent Color configuration.
  2. **Language**: System Default, English, and Malayalam selection.
  3. **Reader Preferences**, all used by the reader:
     - **Remember position**: open each file at the page where you left it. When off, files open at page 1, no page is saved, and Home shows no Continue reading card or "% read" (pages saved earlier are kept and come back when it is turned on again).
     - **Page indicator**: a "Page x of y" pill in full screen while the page moves; it fades 1.5 s after it stops (with auto-scroll, it shows when the page changes).
     - **Reading time estimates**.
     - **Invert PDF Colors**: files open in night colours; the reader menu switch changes it for one file only.
     - **Default Page Layout** (Auto, Continuous, Single Page): used for a file that has no view mode of its own yet. Very large files still open in Single page.
     - **Double-tap zoom** behaviour.
  4. **Read Aloud (TTS)**: Malayalam voice toggle, voice installer helper, auto-scroll toggle, speech rate slider, pitch slider, and sentence pause slider.
  5. **Virtual PDF Printer**: Virtual printer enable/disable toggle, default paper size (A4, Letter, Legal), color mode (Color, Grayscale, Monochrome), default orientation (Auto, Portrait, Landscape), and printer cache cleaner.
  6. **Storage & Privacy**: Remember recent files toggle, bulk "Clear recent files" action, temporary cache cleaner, and "Delete all data" (removes recents, reading positions, marks, trusted certificates, settings, cached and printed files, and saved file permissions — never the user's own PDFs).
  7. **Trust Store**: Certificate list, import custom certificates, export individual/all certificates, and delete certificates.
  8. **App Permissions**: Transparent breakdown explaining Scoped Storage, zero internet access, no broad storage permissions, and no audio recording.
  9. **Help Center**: Centralized access to 6 detailed user guides.
  10. **About Screen**: Data-driven from `assets/config/app_config.json`, displaying app name, description, version/build number, author, email, license statement, and AI/IDE development tools.

### 2.9 Built-In Help & User Guides

- **PDF Printer Setup Guide (`/help/pdf-printer`)**: Instructions for enabling and configuring Android's system virtual print service.
- **Unicode & Malayalam Printing Guide (`/help/unicode-printing`)**: Step-by-step guide for capturing print jobs from other apps, font embedding, and preserving complex Indic/Malayalam glyph shaping without broken ligatures.
- **Read Aloud & Malayalam Voice Guide (`/help/tts`)**: Guide to setting up TTS, downloading offline Malayalam voice engines, and configuring speech speeds and sentence pauses.
- **Organizing & Modifying Pages Guide (`/help/page-ops`)**: Overview of page operations (reorder, rotate, delete), booklets, N-up grids, and the strict copy-on-write safety guarantee.
- **Digital Signatures & Trust Store Guide (`/help/signatures`)**: Explanation of cryptographic signature validation, certificate chains, and trust store management.
- **Privacy & Scoped Storage Guide (`/help/privacy-storage`)**: Details on the no-internet privacy guarantee, Scoped Storage (SAF) boundaries, and cache cleanup.

### 2.10 Device Sync (Settings and PDFs, by QR Code or Local WiFi)

- **Where**: Settings › Device sync (`/settings/device-sync`). One rule: the phone that has the settings shows a code, the other phone scans it.
- **Settings by QR only**: the settings travel inside the QR code itself. No network is used.
- **Settings by WiFi**: the QR code holds the phone's private WiFi/hotspot address, a random port and a one-time 256-bit key. The other phone connects directly, and every message is encrypted and checked with AES-256-GCM. The session accepts one phone, then stops listening, and ends after 3 minutes, when the screen closes, or when the app goes to the background.
- **What is copied**: an allow-list of settings (theme, accent colors, font, text size, language, reader options, read-aloud speed/pitch/pause/scroll, print defaults, remember options, auto signature check). The Malayalam voice choice and the PDF printer switch are not copied because they depend on each phone. Recent files, reading positions, annotations, bookmarks and trusted certificates are never copied.
- **Safe receiving**: the receiving phone lists the settings that will change and applies nothing until the user taps Apply. Unknown or out-of-range values are skipped. A scanned code that points outside the local network is refused.
- **Never a dead button**: no WiFi shows how to fix it (same WiFi, hotspot, or QR only); a camera that cannot start shows why and offers the system settings.
- **Send PDFs (local WiFi only)**: on Home, long-press a recent file to start selecting (tap more to add, up to 50), then tap **Send to nearby phone**; or use **Send to nearby phone** in the viewer menu for the open PDF. The phone shows a QR code; the other phone scans it in Device sync › Receive.
- **Receive PDFs**: the receiving phone lists the file names and sizes and the folder they will be saved in. The folder is chosen once with the system folder picker and remembered (**Saving to: <folder>** with a **Change** button). Nothing is received until the user taps **Accept**.
- **Checks on every file**: exact size, SHA-256 and the `%PDF-` header are checked after the last byte arrives. A file that fails is not saved and is named in the result. Saved files are new files (a name clash becomes `name (2).pdf`), are added to Recents (if "Remember recents" is on), and are never opened automatically.
- **Large files**: content travels in 256 KiB encrypted pieces with flow control, so a big PDF never has to fit in memory on either phone.
