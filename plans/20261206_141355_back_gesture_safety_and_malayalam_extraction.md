# Back gesture safety (signature pad, Organize, search) and Malayalam text extraction

**Status:** completed

## Background

A device test on 2026-12-06 (dev flavor, Android 10 and Android 17, with 3-button and
gesture navigation) found four problems that lose user work or give wrong results.
This plan fixes those four. Other findings from the same test are listed at the end as
"not in this plan".

## Issues

### G1. Signature pad: a stroke near the edge throws the signature away

The drawing area of the signature pad reaches almost to the screen edges (12 dp padding).
With gesture navigation, Android uses a strip on each side edge for the system back
gesture. A pen stroke that starts in that strip is taken as "back", and the screen closes.
The pad has no `PopScope`, so the drawn strokes are lost with no warning.
Seen on the test phone: a stroke started 40 px from the edge closed the pad.

### G2. Organize pages: back loses every edit with no warning

After rotating, deleting or moving pages, one back gesture (or the back key) closes the
Organize screen, and all edits are lost. There is no "Discard changes?" question.
When pages are selected, back also closes the screen instead of only clearing the
selection (Home's "See all" screen already clears selection first).

### G3. Search: back leaves the PDF instead of closing the search bar

With search open, the first back hides the keyboard. The second back leaves the reader
and goes to Home. Users expect back to close the search bar first (as in most Android
apps). The same happens with the annotate toolbar: back leaves the PDF instead of
leaving annotate mode.

### E1. Extract text turns Malayalam into broken text

`Extract & Convert → Extract text` uses PdfBox (`PdfBoxHandler.extractText`). For
Malayalam PDFs, PdfBox maps many glyphs to control characters. Checked on the device:
`മൂല ശ്ലോകം` was saved as `മൂ\x1e രോ\x1b\x08ക\x0b`. The same page reads correctly in
search, copy and read aloud, because those use pdfium text through `PdfTextSource`
(with `TextLayoutRepair`). Batch "Extract text" has the same problem, because it also
calls PdfBox.

## Files to change

| File | Change |
|---|---|
| `lib/core/widgets/discard_changes_dialog.dart` (new) | Shared "Discard changes?" dialog: returns `true` only when the user picks Discard. |
| `lib/features/sign_document/presentation/signature_pad_screen.dart` | `PopScope` + discard dialog when strokes exist; keep the drawing area out of the system gesture strips. |
| `lib/features/page_ops/presentation/widgets/organize_pages_screen.dart` | `PopScope`: back clears selection first; asks before throwing away unsaved edits. |
| `lib/features/viewer/presentation/viewer_screen.dart` | `PopScope`: back closes search first, then annotate mode, then leaves. |
| `lib/features/reading/data/pdf_text_extractor.dart` (new) | Builds the text of a page range from a `PageTextSource` (pdfium + `TextLayoutRepair`). |
| `lib/features/extraction/data/extraction_service.dart` | `extractText` / `extractTextToFile` use the pdfium extractor instead of PdfBox. |
| `lib/features/page_ops/data/page_ops_service.dart` | Batch "Extract text" uses the same pdfium extractor. |
| `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` | New strings (below). Then `flutter gen-l10n`. |
| `test/core/widgets/discard_changes_dialog_test.dart` (new) | Dialog returns true/false for each button. |
| `test/features/sign_document/presentation/sign_document_widgets_test.dart` | Back with strokes asks first; back with no strokes closes at once; pad is inset by the gesture insets. |
| `test/features/page_ops/presentation/organize_pages_screen_test.dart` | Back with selection clears it; back after an edit asks; "Keep editing" stays; "Discard" leaves; back with no edits leaves at once. |
| `test/features/viewer/presentation/viewer_back_test.dart` (new, or in an existing viewer test) | Back closes search first, then annotate mode, then pops. |
| `test/features/reading/data/pdf_text_extractor_test.dart` (new) | Joins pages in order, clamps the range, skips nothing silently, keeps Malayalam text as given. |
| `test/features/extraction/data/extraction_service_test.dart` | Update: no longer expects the `extractText` channel call. |
| `docs/features.md` | Note back behaviour and that text extraction uses the same text as search. |

No Kotlin change. The PdfBox `extractText` method stays in `PdfBoxHandler.kt` and
`pdfbox_channel.dart` for now (unused). Removing it is a small follow-up, kept out so this
change does not touch the platform folder.

## Fix

### Shared dialog

`showDiscardChangesDialog(context, body)` → `Future<bool>`. Title "Discard changes?",
two buttons: "Keep editing" (default, returns false) and "Discard" (returns true).
Dismissing the dialog by tapping outside or by back counts as "Keep editing".

### G1 — signature pad

1. Wrap the `Scaffold` in `PopScope(canPop: _strokes.isEmpty && !_saving, ...)`.
   In `onPopInvokedWithResult`, when the pop was blocked and strokes exist, show the
   discard dialog; on Discard, pop. While saving, back does nothing.
2. Read `MediaQuery.systemGestureInsetsOf(context)` and use
   `max(12, insets.left)` / `max(12, insets.right)` as the side padding of the drawing
   area. On 3-button phones the insets are 0, so the layout does not change there.
   With gesture navigation the drawing area starts after the back strip, so a stroke
   cannot start inside it.
3. Because `PopScope(canPop: false)` turns off the predictive back preview, the user does
   not see the screen sliding away while the dialog is shown.

### G2 — Organize pages

1. Keep a copy of the starting state (page order + rotations). `_hasEdits` is true when
   the current list differs from it (order, count or any rotation).
2. `PopScope(canPop: _selectedIndices.isEmpty && !_hasEdits && !_saving)`.
   On a blocked pop: if pages are selected, clear the selection and stay; otherwise, if
   there are edits, show the discard dialog; on Discard, pop.
3. After a successful Save, the screen pops itself as now (the pop is allowed because it
   comes from code after saving; `_saving` handling is kept as it is).

### G3 — viewer back order

`PopScope(canPop: !_searching && !_annotateMode)`. On a blocked pop:
1. if search is open → `_closeSearch()`;
2. else if annotate mode is on → leave annotate mode (same as tapping the pencil).
The keyboard still closes first on its own, so with search open: back 1 hides the
keyboard, back 2 closes search, back 3 leaves the PDF. The Contents drawer keeps its own
back handling (it already closes first).

### E1 — extraction through pdfium

1. New `PdfTextExtractor` with one job: `Future<String> extract(PageTextSource source,
   {int start, int end})`. It clamps the range to the document, reads each page through
   `PageTextSource.page()`, and joins pages with a blank line between them. It does not
   open files itself, so it can be tested with a fake `PageTextSource`.
2. `ExtractionService.extractText(path, password, startPage, endPage)` opens the file
   with pdfrx (`PdfDocument.openFile`, password given once and dropped after), wraps it in
   `PdfTextSource`, calls the extractor, and always closes the document (`try/finally`).
   A wrong or missing password still throws `PdfPasswordRequiredException`, so the
   existing friendly message keeps working.
3. Batch "Extract text" in `page_ops_service.dart` calls the same service method.
4. A page with no text (scanned) gives an empty part, same as before; the dialog's
   existing "no text found" handling stays.

Why pdfium and not a PdfBox fix: the wrong code points come from how PdfBox reads this
kind of font. Search already proves that pdfium + `TextLayoutRepair` reads it correctly,
and using one text source for search, copy, read aloud and extraction keeps them
consistent.

### New strings (all three languages; please have a native reader check ml and sa)

| Key | en | ml | sa |
|---|---|---|---|
| `titleDiscardChanges` | Discard changes? | മാറ്റങ്ങൾ ഉപേക്ഷിക്കണോ? | परिवर्तनानि त्यज्यन्तां किम्? |
| `bodyDiscardPageEdits` | Your page changes are not saved yet. If you leave now, they will be lost. | താളുകളിൽ വരുത്തിയ മാറ്റങ്ങൾ ഇതുവരെ സൂക്ഷിച്ചിട്ടില്ല. ഇപ്പോൾ പുറത്തുപോയാൽ അവ നഷ്ടപ്പെടും. | पृष्ठेषु कृतानि परिवर्तनानि अद्यापि न रक्षितानि। इदानीं निर्गम्यते चेत् तानि नश्यन्ति। |
| `bodyDiscardSignature` | Your signature is not saved yet. If you leave now, it will be lost. | ഒപ്പ് ഇതുവരെ സൂക്ഷിച്ചിട്ടില്ല. ഇപ്പോൾ പുറത്തുപോയാൽ അത് നഷ്ടപ്പെടും. | हस्ताक्षरम् अद्यापि न रक्षितम्। इदानीं निर्गम्यते चेत् तत् नश्यति। |
| `actionDiscard` | Discard | ഉപേക്ഷിക്കുക | त्यज्यताम् |
| `actionKeepEditing` | Keep editing | തുടർന്ന് തിരുത്തുക | सम्पादनं क्रियताम् |

Each key gets an `@key` description in `app_en.arb`. Button labels stay within the label
length limits (checked by `test/l10n/label_length_test.dart`).

## Security impact

None. No new permission, network, storage location, dependency or platform-folder change.
Text extraction moves from PdfBox (native) to pdfrx (already used to show the PDF). The
password for a locked PDF is passed once to pdfrx and not kept, as today. Extracted text
is still written only to the app's private `cache/extracted/` folder.

## Testing

- `flutter gen-l10n`, `dart format .`, `flutter analyze` (0 issues), `flutter test` (all).
- On a phone with **gesture navigation** (Android 17 test phone) and a 3-button phone
  (Android 10):
  - Signature pad: draw, then back → dialog; Keep editing keeps strokes; Discard leaves.
    Start a stroke at the very edge of the pad → it draws, no back.
  - Organize: rotate a page, back → dialog. Select pages, back → selection clears.
    No edits, back → leaves at once.
  - Reader: open search, back ×3 → keyboard, search bar, then Home. Annotate mode, back →
    leaves annotate mode, stays in the PDF.
  - Extract text from the Malayalam Gita PDF page → `മൂല ശ്ലോകം` reads correctly in the
    preview and in the saved `.txt` file (no control characters). Same for an English PDF.
- Run `android\gradlew --stop` after builds and check no Gradle/Kotlin daemon is left.

## Not in this plan (found in the same test; separate plans later)

- Single page mode: pages do not snap after a swipe; edge swipe to go back a page leaves
  the PDF.
- Double-tap zoom setting is not used by the reader (dead setting).
- Long-press text: no copy menu (needs a manual check first).
- Malayalam search does not match part of a letter (`ലലിത` vs `ലലിതാ`).
- Compress can make a file bigger and still says "compressed".
- Organize on a locked PDF fails only at Save; wrong password gives no message.
- Hard-coded English in `extraction_dialog.dart` ("Select operation:", "Page range:").
- Out-of-date TTS settings text `descSettingsMalayalamVoiceOff`.
- Malayalam wording review (transliterated words, പേജ് vs താൾ).
- The user-reported back-gesture screenshot (layers drawn over each other) could not be
  reproduced; waiting for exact steps.
