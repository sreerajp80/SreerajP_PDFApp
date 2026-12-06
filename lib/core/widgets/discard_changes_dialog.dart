import 'package:material_ui/material_ui.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

/// Asks whether to throw away unsaved work before leaving a screen.
///
/// Returns true only when the user picks "Discard". "Keep editing", a tap
/// outside the dialog and the back gesture all keep the work (false), because
/// losing work by accident is worse than one more tap.
///
/// [body] says what will be lost, in the screen's own words.
Future<bool> showDiscardChangesDialog(
  BuildContext context, {
  required String body,
}) async {
  final l10n = AppLocalizations.of(context);
  final discard = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.titleDiscardChanges),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.actionDiscard),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.actionKeepEditing),
        ),
      ],
    ),
  );
  return discard ?? false;
}
