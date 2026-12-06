# Change log: action snackbars no longer outlive their screen

Implements plan: `plans/20261206_104844_action_snackbars_owned_by_screen.md`

Follows: `change_log/20261206_102827_voice_hint_snackbar_stuck.md` (which added
the `ScreenSnackBars` mixin).

## What was wrong

A snackbar with a button ("Try again", "Undo") does not hide by itself. The app
has one message host for all screens, so when its screen closed, the message
stayed on the next screen with a dead button.

While checking each one, two more problems were found:

- A snackbar's button cannot be tapped while a dialog or bottom sheet is open.
  The snackbar is drawn under the dialog's barrier, so a tap closes the dialog
  instead. So "Try again" in four dialogs/sheets never worked.
- The Page tools sheet used its own `context` after it had closed. For Split,
  Compress and Merge, if the work took longer than the sheet's close animation,
  the "Working…" dialog never closed and no result or error was shown.

## What changed

Screens now own their action messages (`ScreenSnackBars`, removed when the
screen closes):

- `lib/features/page_ops/presentation/widgets/organize_pages_screen.dart` —
  "Page removed" + Undo, and save failed + Try again. Undo also checks
  `mounted`.
- `lib/features/printer/presentation/import_screen.dart` — save failed + Try
  again.
- `lib/features/settings/presentation/storage_settings_screen.dart` — delete
  all data failed + Try again.
- `lib/features/signature/presentation/trust_store_screen.dart` — now a
  `ConsumerStatefulWidget`; export one / export all failed + Try again. Try
  again uses the screen's own `mounted` and `context`.

Page tools sheet (the reader owns its messages):

- `lib/features/page_ops/presentation/page_ops_sheet.dart`
  - `showPageOpsSheet` takes a new required `showMessage` callback.
  - Split, Compress and Merge now run their progress dialog, result dialog and
    messages on the calling screen's `context`, not the closed sheet's. The
    progress dialog is closed on the root navigator, the same one `showDialog`
    opens it on.
  - The empty-result and failure messages go through `showMessage`.
- `lib/features/viewer/presentation/viewer_screen.dart` — passes
  `showMessage: showScreenSnackBar`.

Dead "Try again" buttons removed (the error text stays; the dialog's own
button tries again):

- `lib/features/page_ops/presentation/widgets/watermark_dialog.dart`
- `lib/features/printer/presentation/widgets/n_up_dialog.dart` (save and print;
  both now use one small `_showError` helper)
- `lib/features/page_ops/presentation/widgets/page_ops_result_dialog.dart`
- `lib/features/signature/presentation/widgets/signature_detail_sheet.dart`

No new strings. No dependency, permission, storage or platform change.

## Tests

- `test/features/page_ops/presentation/page_ops_sheet_test.dart` — the sheet
  is now opened from a host that uses `ScreenSnackBars`. New test: a Split that
  fails after one second closes "Working…", shows "Try again" on the host, and
  Try again runs the split again.
- `test/features/page_ops/presentation/organize_pages_screen_test.dart` — new
  test: the Undo message goes away when the organizer closes.
- `test/features/page_ops/presentation/watermark_dialog_test.dart` — new test:
  a failed apply shows the error, keeps the dialog open, and the message has no
  button.

## Checks

- `dart format`: no changes needed.
- `flutter analyze`: no issues.
- `flutter test`: all 729 tests pass.
- Manual check on a phone: still to be done by the user. In the reader, Page
  tools → Split (or Compress) on a normal PDF should show the result dialog.

## Not done (possible follow-ups)

- Showing dialog errors inside the dialog (above its buttons) instead of in a
  snackbar under the barrier.
- Other places that use a closed dialog's or sheet's `context` after an
  `await` were not checked one by one.
