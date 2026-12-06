# Back gesture safety and Malayalam text extraction

Implements plan: [plans/20261206_141355_back_gesture_safety_and_malayalam_extraction.md](../plans/20261206_141355_back_gesture_safety_and_malayalam_extraction.md)

## What changed

### Back safety (G1, G2, G3)

- **New shared dialog** `lib/core/widgets/discard_changes_dialog.dart`:
  `showDiscardChangesDialog(context, body:)` asks "Discard changes?". It returns true only for
  "Discard". "Keep editing" is the default button. Tapping outside the dialog or pressing back
  keeps the work.
- **Signature pad** (`lib/features/sign_document/presentation/signature_pad_screen.dart`):
  - It is wrapped in `PopScope`. Back with strokes on the pad asks first; with nothing drawn,
    back leaves at once. While saving, back does nothing.
  - The drawing area's side padding is now at least `MediaQuery.systemGestureInsetsOf`, so with
    gesture navigation a stroke cannot start inside the system back strip. With 3-button
    navigation the insets are 0, so the layout is unchanged.
- **Organize pages** (`lib/features/page_ops/presentation/widgets/organize_pages_screen.dart`):
  - It is wrapped in `PopScope`. Back first clears a page selection. Then, if pages were moved,
    removed or turned, it asks before throwing the edits away.
  - Four quarter turns back to 0° count as "no edit".
- **Reader** (`lib/features/viewer/presentation/viewer_screen.dart`):
  - It is wrapped in `PopScope`. Back now closes the search bar first, then leaves annotate
    mode, and only then leaves the PDF.
  - The order is decided by a small pure function, `viewerBackStep`, in the new file
    `lib/features/viewer/presentation/viewer_back.dart`. That way it can be tested without
    pdfium. The plan did not name this file; it was added because no test can pump the full
    viewer.
  - The AppBar back arrow follows the same order, because it uses `maybePop`.

### Text extraction through pdfium (E1)

- **New** `lib/features/reading/data/pdf_text_extractor.dart`:
  - `PdfTextExtractor` builds the text of a page range from a `PageTextSource`. This is the same
    text that search, copy and read aloud use (pdfium plus `TextLayoutRepair`).
  - It clamps the range and puts a blank line between pages.
  - `PdfFileTextReader` is a small interface, and `PdfiumFileTextReader` is its pdfrx version.
    The pdfrx version opens the file, gives the password once, turns pdfrx errors into the
    app's `PdfPasswordRequiredException` / `PdfCorruptException`, and always closes the
    document.
- **Added during the phone check** (not in the plan's text, but needed for its "no control
  characters" check): pdfium writes a hyphen that breaks a word at a line end as U+0002. The
  extractor now turns it back into `-` and drops other control characters (tab, line feed and
  carriage return stay). `PdfTextExtractor.clean` does this.
- `lib/features/extraction/data/extraction_service.dart`: `extractText` and
  `extractTextToFile` use the pdfium reader instead of PdfBox. The reader can be swapped in
  tests (`textReader:`).
- `lib/features/page_ops/data/page_ops_service.dart`: batch "Extract text" uses the same
  reader.
- PdfBox `extractText` (Kotlin and `pdfbox_channel.dart`) is left in place, unused, as the
  plan says.

### Strings

New keys in `app_en.arb`, `app_ml.arb` and `app_sa.arb`, each with an `@` description in en:
`titleDiscardChanges`, `bodyDiscardPageEdits`, `bodyDiscardSignature`, `actionDiscard`,
`actionKeepEditing`. `flutter gen-l10n` was run.

**Please have a native reader check the Malayalam and Sanskrit wording** (see the plan's
table). This is most important for the Sanskrit "Keep editing" (`सम्पादनं क्रियताम्`), which
is close in meaning but not a word-for-word match.

### Docs

`docs/features.md`: there is a new "Back button and back gesture" item in 2.1, and the Text
Extraction item in 2.5 now says it uses the same text source as search.

## Tests

- New tests:
  - `test/core/widgets/discard_changes_dialog_test.dart`
  - `test/features/reading/data/pdf_text_extractor_test.dart`
  - `test/features/viewer/presentation/viewer_back_test.dart`
- Updated tests:
  - `test/features/sign_document/presentation/sign_document_widgets_test.dart`: back with and
    without strokes, Keep editing, Discard, and the pad keeping clear of the gesture strips.
  - `test/features/page_ops/presentation/organize_pages_screen_test.dart`: no edits, a
    selection, Keep editing, Discard, and a turn that was undone by hand.
  - `test/features/extraction/data/extraction_service_test.dart` and
    `test/features/page_ops/data/page_ops_service_enhancements_test.dart`: they now use fake
    text readers and check that PdfBox is not called for text.
- `dart format .`: no changes. `flutter analyze`: no issues. `flutter test`: all passed.

## Phone check (dev flavor, debug build)

- **Android 10 phone, 3-button navigation, English:**
  - Search: back 1 hides the keyboard, back 2 closes search, back 3 goes Home.
  - Annotate: back 1 leaves annotate mode, back 2 goes Home.
  - Organize: back with no edits leaves; with a selection it clears the selection; after a
    rotate it asks. Keep editing stays and Discard leaves.
  - Signature pad: empty pad leaves at once; after drawing it asks. Keep editing keeps the
    stroke and Discard leaves.
  - Extract text, Malayalam Gita, all 141 pages: about 22 s on this slow phone (debug build).
    Malayalam reads correctly, `മൂല ശ്ലോകം` appears 73 times, and there are 0 control
    characters. An English PDF page also extracts correctly.
- **Android 17 phone, gesture navigation, Malayalam UI:**
  - The pad now starts after the gesture strip.
  - A stroke started right at the pad's edge draws, and the screen does not go back.
  - An edge back swipe with a stroke shows the Malayalam dialog. With an empty pad, the swipe
    leaves at once.
  - Search: swipe 1 hides the keyboard, swipe 2 closes search, swipe 3 goes Home.
  - Organize: a swipe clears the selection; after a rotate it asks.
  - The phone was set back to 3-button navigation after the check.
- `gradlew --stop` was run; no Gradle or Kotlin daemon was left.

## Seen during the check, not fixed here

- Extracted text still joins some Malayalam words with no space (for example
  "അർത്ഥമാണ്താഴെ"). This comes from the same word-spacing repair that search uses.
- On a narrow phone, the Extract & Convert dialog wraps "All pages" letter by letter in the
  page range buttons.
- The "These marks are saved only inside this app" banner stays at the top of the reader after
  leaving annotate mode.
