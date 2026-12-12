# Changelog

All notable changes to the Folio app project will be documented in this file.

---

## [Unreleased]

*   **Changed** the reader controls. A two-finger tap on the page now goes to full screen and starts auto-scroll (before, it zoomed the page). A new **Full screen** button sits in the bottom bar next to Reset zoom. **View mode** is now a button in the top bar, and **Annotate** moved into the ⋮ menu.
*   **Fixed** four Reader settings did nothing. **Invert PDF Colors** now opens files in night colours. **Default Page Layout** now picks the layout for files you have not opened before. **Remember position** can now be turned off: files then open at page 1, and Home hides Continue reading and "% read" (your saved pages come back if you turn it on again). **Page indicator** now shows a "Page x of y" label in full screen while the page moves. Device sync can now send the **Auto** layout.
*   **Fixed** the **Double-tap zoom** reader setting did nothing: a double tap on a page had no effect. A double tap now fits the page width or zooms to 200% on the spot you tapped, as set in Settings › Reader. Double-tap again to go back to the zoom you had.
*   **Added** full-screen reading with auto-scroll. In the reader, tap **Full screen** in the bottom bar, then press Play: the pages move up by themselves. Tap with two fingers to pause or play. Double-tap the top half of the screen to go faster, the bottom half to go slower (10 speeds, remembered for next time). A finger on the page holds it still; lift it and scrolling goes on. The screen stays on while it plays. Back leaves full screen.
*   **Fixed** on some phones, **Open PDF** opened another installed app instead of the phone's file picker. Files picked that way opened once, but showed "Can't reopen file" in Recent files after the app was closed. Open PDF, Merge (add files), importing a certificate, importing a signature picture and choosing the Device sync folder now always open the phone's own file picker, which keeps lasting access.
*   **Internal** cleanup: removed code and texts the app no longer used (an unused version file and its build step, two unused providers, an unused PDF check, 41 unused texts in each language, and the unused `cupertino_icons` package). Nothing changes for users.
*   **Changed** Home is now a Library. A **Continue reading** card shows the file you were reading: a picture of its first page, "Page 7 of 19 · 37% read", a progress bar, **Resume** and **Listen** (opens it and starts reading aloud). Your other recent files sit below as page covers with their progress; long-press one to send it to a nearby phone or remove it. **See all** opens the full list, where you can still select several files to send.
*   **Fixed** reopening a PDF forgot the page you were on, so it always started again on page 1 and Home dropped it from the Continue reading card. Your page is now kept, and Home shows it as soon as you come back from the reader.
*   **Changed** Find: the search options (sound-alike, joined words, exact, ignore accents) are now chips under the search field instead of a hidden menu. A new bar at the bottom shows which pages have matches; tap it to jump to the nearest one.
*   **Changed** Page tools is now a grid of tools in three groups (Arrange pages, Combine & shrink, Protect & mark) and says up front that your original file is never changed.
*   **Changed** new files from every tool are now named after the original document, plus the tool and the date and time, for example `Invoice_merged_20261115_143205.pdf` instead of `merged_1794724698861.pdf`. This covers merge, split, organize, compress, protect, unlock, trim margins, booklet, watermark, N-up, batch, annotation export and share-to-PDF. Split pages are named `Invoice_page_01.pdf` onward, so they sort in page order. Malayalam file names are now kept instead of being turned into underscores.
*   **Added** Sign: put your handwritten signature on a PDF (viewer menu › Sign). Draw it on the screen, or import a photo or scan of it; "Remove background" makes the paper see-through. Drag the signature anywhere on any page, resize it, add it to more pages, and tap Done to get a new signed copy, named after the original with the date and time added, for example `Invoice_signed_20261115_143205.pdf` (the original is never changed). Your signatures are kept on this phone for next time. This adds a picture of your signature; it is not a digital (certificate) signature.
*   **Changed** the recent files list no longer marks files as "Not available". The mark was often wrong: it showed files that still exist as missing, and files that would stop opening after a restart as fine. Tap a file to open it; if it can't be opened, a dialog lets you find it again or remove it. The dialog now also explains that files picked through another app in the file picker can be reopened only until the app closes.
*   **Added** read aloud can read the whole document. A new button in the read-aloud bar switches between "this page only" and "whole document". In whole-document mode it goes on to the next page by itself, skips blank pages, and turns the screen to the page being read when **Scroll with speech** is on (this setting did nothing before). It stops at the end of the document, or on a page whose language has no voice, and says why.
*   **Fixed** pressing play after Pause started the page again from the top. It now carries on, starting again from the sentence that was cut off.
*   **Changed** Malayalam is read in shorter pieces (100 characters instead of 200), so a new speed is heard within a few seconds.
*   **Fixed** the speed button did nothing for Malayalam (and other text without full stops). A whole page was sent to the voice as one piece. Text is now read in short pieces, so speed, Pause and Stop work within a few seconds.
*   **Changed** read aloud no longer reads Malayalam or Sanskrit pages with the English voice. It shows why instead: the Malayalam voice is off or not installed (with a Settings button), or there is no Sanskrit voice.
*   **Fixed** read aloud kept talking after you closed the PDF. It now stops when the reader closes, and when you turn the read-aloud bar off with the speaker icon.
*   **Fixed** read aloud was twice as fast as it should be. 1× is now normal speed, and the Settings slider really goes from 0.5× to 2×. If you had set a speed before, it will now sound half as fast.
*   **Added** a speed button in the read-aloud bar. Each tap changes the speed (0.75×, 1×, 1.25×, 1.5×, 2×), starting from the next sentence.
*   **Fixed** Pause could read one more sentence before stopping when the sentence pause was set to 0.
*   **Fixed** search now scrolls to the first match even when it is on a later page. Before, the view stayed where it was until you tapped Next.
*   **Fixed** search could miss whole pages of a PDF (and read-aloud could skip them) when a page had not finished loading yet. The page is now waited for, and an unloaded page is tried again instead of being treated as empty.
*   **Fixed** Organize pages: a rotated page now shows its thumbnail turned, not only a "90°" label.
*   **Fixed** Malayalam and Sanskrit texts now use the app's own name (ഗ്രന്ഥം / ग्रन्थः) instead of "Folio". Where a text points to an Android screen, "(Folio)" is added, because Android shows the name in the phone's language.
*   **Fixed** the release build no longer asks for permission to read shared storage. Android added it automatically because of the camera library; the app never used it.
*   **Added** sending PDFs to a nearby phone over your local WiFi: long-press recent files on Home to select them, or use "Send to nearby phone" in the viewer menu. The other phone scans the code in Device sync › Receive, sees the files, and taps Accept. Each file is checked on arrival and saved as a new file in a folder you choose once (shown as "Saving to" with a Change button).
*   **Added** Device sync (Settings › Device sync): copy your settings to another phone. One phone shows a QR code, the other scans it. "QR only" needs no network; "WiFi" connects the two phones directly on your local WiFi or hotspot, encrypted with a one-time key. You see what will change and nothing is applied until you tap Apply.
*   **Changed** permissions: the app now declares `INTERNET` (used only for Device sync on the local WiFi, never for an internet server) and `CAMERA` (used only to scan a Device sync code). The privacy texts now say "no internet servers" instead of "100% offline".
*   **Changed** the app name to **Folio** (Malayalam: ഗ്രന്ഥം, Sanskrit: ग्रन्थः). The launcher, About screen, print service and help texts use the new name. Existing installs update normally.
*   **Fixed** text watermarks in Malayalam, Sanskrit and other non-Latin scripts. They used to fail; now the letters are drawn and joined correctly.
*   **Changed** the watermark default text and preset words now follow the app language.
*   **Fixed** search, copy and read-aloud in PDFs made by LibreOffice (common for Malayalam and Sanskrit). Words were often split by a stray space or joined without one, so many words could not be found.
*   **Changed** a few remaining English labels (language "Auto", paper sizes, image quality, "No text found", signature overlay) now follow the app language.

---

## [2.2.0] - 2026-07-18

### Phase 8 — Hardening & Release
*   **Added** secure release signing configuration via Strategy A (local `key.properties`).
*   **Added** `android/key.properties.example` template for development setup.
*   **Added** Gradle enforcement check (`afterEvaluate`) to block unsigned production builds.
*   **Fixed** database unit test failures in `migration_v3_test.dart` due to the Phase 7 database version increase.
*   **Added** comprehensive security documentation in `docs/security.md`.
*   **Updated** architectural records in `docs/architecture.md`.
*   **Audited** native dependencies (e.g. `pdfrx` / PDFium) for Android 16 KB memory page size compliance.
*   **Verified** offline compliance in the production Android manifest (omitted internet permissions).

---

## [2.1.0] - 2026-07-18

### Phase 7 — Digital Signature Verification
*   **Added** native Kotlin method channel `in.sreerajp.pdfapp/signature` for verification.
*   **Added** local PKCS#7 signature verification using repackaged Bouncy Castle.
*   **Added** offline certificate chain validation via Android `CertPathValidator`.
*   **Added** local trust store database (v4 table `trust_store`) for user-managed trusted certificates.
*   **Added** bundled EU Trusted Lists (EUTL) as read-only assets for global trust validation.
*   **Added** green checkmark UI states and invalid signature diagnostics in the reader screen.
*   **Added** "Trusted certificates" management screen under settings.

---

## [2.0.0] - 2026-07-17

### Phase 6 — PDF Printer
*   **Added** share target to convert incoming text/images into a new PDF.
*   **Added** integration with the native Android printing framework to print whole documents, page ranges, or text.
*   **Added** UI states stating limits on complex script rendering in pure text-to-pdf conversion.

---

## [1.5.0] - 2026-07-17

### Phase 5 — Annotation Overlay Layer
*   **Added** app-side overlay layer (highlights, underlines, strikethroughs, sticky comments, bookmarks).
*   **Added** database migration v3 (`annotations` table) to persist overlay marks by document fingerprint.
*   **Added** canvas overlay drawing matching page scroll and zoom.
*   **Added** native export option using PdfBox-Android to save overlay annotations into a real PDF copy.

---

## [1.4.0] - 2026-07-16

### Phase 4 — Page Operations (Copy-On-Write)
*   **Added** page operation channels (merge, split, organize, compress, protect, unlock).
*   **Added** copy-on-write enforcement ensuring original files are never modified.
*   **Added** secure in-memory password management for locked/unlocked PDFs.

---

## [1.3.0] - 2026-07-15

### Phase 3 — Extraction & Sharing
*   **Added** content extraction (plain text, embedded images, form fields).
*   **Added** conversion service to convert PDF to text/images and export page ranges.
*   **Added** native sharing sheet integration.
*   **Added** isolate worker (`compute`) for heavy file operations to maintain UI responsiveness.

---

## [1.2.0] - 2026-07-15

### Phase 2 — Reading Search & TTS
*   **Added** text search with highlights and match navigation.
*   **Added** NFC normalization and `SearchNormalizer` supporting Malayalam Sandhi and Devanagari Sanskrit.
*   **Added** scanned-PDF detection and fallback screens.
*   **Added** shared `TtsService` supporting English and Malayalam read-aloud options.
*   **Added** Malayalam voice check, toggle, and guided installation flow.

---

## [1.1.0] - 2026-07-14

### Phase 1 — Core Viewing & Navigation
*   **Added** Storage Access Framework (SAF) file picker and "Open with" intent handling.
*   **Added** database migration v2 (`recent_files`, `reading_positions`).
*   **Added** lazy page rendering via `pdfrx` / PDFium.
*   **Added** double-tap zoom, pinch-zoom, and reading position memory.
*   **Added** light, dark, and sepia reader themes.

---

## [1.0.0] - 2026-07-14

### Phase 0 — Project Scaffolding
*   **Added** core project structure (Tier 2 feature-first folder architecture).
*   **Added** application configurations and about screens.
*   **Added** logger, global exceptions boundary, and sqflite schema baseline.
