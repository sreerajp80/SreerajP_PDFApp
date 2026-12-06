# Plan: action snackbars must not outlive their screen

**Status:** completed

Follows: `plans/20261206_101900_voice_hint_snackbar_stuck.md` (it added the
`ScreenSnackBars` mixin and listed these screens as a follow-up).

## The issue

The app has one message host (`ScaffoldMessenger`) for all screens. A snackbar
with a button (`SnackBarAction`) does not hide by itself. If its screen closes,
it stays on the next screen, and its button does nothing (the handler checks
`mounted` and returns). The reader's voice message was fixed with
`ScreenSnackBars`. Nine more files show "Try again" or "Undo" snackbars.

I checked each one, and ran two small throw-away probe tests (not kept). They
showed two more facts that change the right fix:

1. **A snackbar's button cannot be tapped while a dialog or bottom sheet is
   open.** The snackbar is drawn on the screen under the dialog's dark barrier.
   A tap there hits the barrier, so it closes the dialog instead. After that the
   button is dead, because the dialog is gone. So the "Try again" in the
   watermark dialog, N-up dialog, result dialog and signature details sheet
   **never works**, in any case.
2. **The Page tools sheet uses its own `context` after it has closed.** For
   Split, Compress and Merge, the sheet closes first, then the work runs. The
   sheet's `context` is unmounted about 0.2 s after closing. So when the work
   ends, `if (!context.mounted) return;` is hit: the "Working…" dialog is never
   closed, and neither the result nor the error is shown. Its "Try again" is
   dead too. (The probe confirmed that a sheet's context is unmounted after it
   closes.)

## Who owns each message, and the fix

| File | Message | Real owner | Fix |
|---|---|---|---|
| `organize_pages_screen.dart` | "Page deleted" + **Undo**; save failed + **Try again** | Organize screen | Use `ScreenSnackBars` |
| `import_screen.dart` | save failed + **Try again** | Import screen | Use `ScreenSnackBars` |
| `storage_settings_screen.dart` | delete all data failed + **Try again** | Storage settings screen | Use `ScreenSnackBars` |
| `trust_store_screen.dart` | export one / export all failed + **Try again** | Trust store screen | Make it a `ConsumerStatefulWidget`, use `ScreenSnackBars` |
| `page_ops_sheet.dart` | Split / Compress / Merge failed + **Try again** | The **reader** (the sheet is already gone) | Run the work on the reader's `context`, and show the message through the reader's `showScreenSnackBar` (see below) |
| `watermark_dialog.dart` | apply failed + Try again | The dialog, but the button is unreachable | Remove the button; keep the error text |
| `n_up_dialog.dart` (2 messages) | save / print failed + Try again | The dialog, but the button is unreachable | Remove the button; keep the error text |
| `page_ops_result_dialog.dart` | save failed + Try again | The dialog, but the button is unreachable | Remove the button; keep the error text |
| `signature_detail_sheet.dart` | export failed + Try again | The sheet, but the button is unreachable | Remove the button; keep the error text |

Why remove the button in the four dialog/sheet cases instead of using the mixin:
the dialog stays open after the error, and its own Apply / Save / Print / Export
button is right there to try again. With the mixin, the user would still see a
"Try again" they cannot tap (it closes the dialog), then it would vanish. That
is still a dead button (hard rule 6). A plain error message hides by itself
after 4 seconds, so it does no harm if it outlives the dialog.

### Page tools sheet, in detail

- `showPageOpsSheet(...)` gets a new required parameter
  `showMessage` (`void Function(SnackBar)`). The reader passes its
  `showScreenSnackBar`. The `context` already passed in (the reader's) is kept
  and given to the sheet as the "host" context.
- `_split`, `_compress` and `_merge` read the service while the sheet is still
  open, then call `_runWithProgress` with the **host** context and the service
  (not the sheet's `context` and `ref`, which die with the sheet).
- `_runWithProgress` shows "Working…", the result dialog, and the error
  messages on the host context. Both of its messages (empty result, failure +
  Try again) go through `showMessage`, so the reader owns them and removes them
  when it closes.
- No change to which tools exist or what they do.

### Small details

- In `organize_pages_screen.dart`, the "N pages deleted" message (no button)
  stays as it is.
- Messages without a button elsewhere stay as they are; they hide by
  themselves.
- No new strings. `actionTryAgain` is still used by the other screens.

## Files to change

- `lib/features/page_ops/presentation/page_ops_sheet.dart`
- `lib/features/page_ops/presentation/widgets/organize_pages_screen.dart`
- `lib/features/page_ops/presentation/widgets/page_ops_result_dialog.dart`
- `lib/features/page_ops/presentation/widgets/watermark_dialog.dart`
- `lib/features/printer/presentation/import_screen.dart`
- `lib/features/printer/presentation/widgets/n_up_dialog.dart`
- `lib/features/settings/presentation/storage_settings_screen.dart`
- `lib/features/signature/presentation/trust_store_screen.dart`
- `lib/features/signature/presentation/widgets/signature_detail_sheet.dart`
- `lib/features/viewer/presentation/viewer_screen.dart` (one call: pass
  `showMessage: showScreenSnackBar` to `showPageOpsSheet`)

Tests:

- `test/features/page_ops/presentation/page_ops_sheet_test.dart`
  - pass the new `showMessage` in the helper;
  - new test: Split with a fake service that fails after a delay. Expect the
    "Working…" dialog to close and "Try again" to show on the host screen.
- `test/features/page_ops/presentation/organize_pages_screen_test.dart`
  - new test: delete a page, see **Undo**, close the screen, Undo is gone.
- `test/features/page_ops/presentation/watermark_dialog_test.dart`
  - new test: when apply fails, the error shows with no button.

## Security impact

None. No network, storage, permission, platform or dependency change.

## Checks after the change

- `dart format` on changed files, `flutter analyze` (0 issues), `flutter test`.
- Manual check on a phone (by the user): in the reader, Page tools → Split on a
  normal PDF should now show the result dialog (before this fix it may stay on
  "Working…").

## Not in this plan (possible follow-ups)

- Showing dialog errors inside the dialog itself (an error line above the
  buttons) would be nicer than a snackbar under the barrier.
- Other places that use a closed dialog's or sheet's `context` after an
  `await` were not checked one by one.
