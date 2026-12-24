import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/popup.dart';

/// A yes/no question. Returns true when [confirmLabel] is tapped.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Popup.color,
      shape: Popup.shape(24),
      title: Text(title),
      content: Text(
        message,
        style: const TextStyle(color: AppColors.glowTextMuted, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel),
        ),
        TextButton(
          key: const Key('confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

/// "Discard changes?" when leaving an edit screen with unsaved changes.
Future<bool> confirmDiscard(BuildContext context) => confirmDialog(
  context,
  title: 'Discard changes?',
  message: 'Your changes on this screen are not saved yet.',
  confirmLabel: 'Discard',
  cancelLabel: 'Keep Editing',
);
