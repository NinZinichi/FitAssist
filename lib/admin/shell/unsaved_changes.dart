import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/gradient_button.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../auth/admin_card.dart' show AdminLink;
import 'admin_widgets.dart';

/// Whether the form that is open has changes that are not saved.
class UnsavedChanges {
  bool any = false;
}

final unsavedChangesProvider = Provider((ref) => UnsavedChanges());

/// For a form's address: asks before leaving it with unsaved changes, for
/// every way out (Back, the menu, the browser's own Back button).
ExitCallback askBeforeLeaving(AuthRepository auth) => (context, state) async {
  final unsaved = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(unsavedChangesProvider);
  // Signed out (e.g. no longer an admin): never stay.
  if (unsaved.any && auth.isSignedIn) {
    final leave = await showDialog<bool>(
      context: context,
      builder: (_) => const _DiscardDialog(),
    );
    if (leave != true) return false;
  }
  unsaved.any = false;
  return true;
};

class _DiscardDialog extends StatelessWidget {
  const _DiscardDialog();

  @override
  Widget build(BuildContext context) => AdminDialog(
    title: 'Discard changes?',
    children: [
      const Text(
        'Your changes are not saved.',
        style: TextStyle(color: AppColors.textMuted, fontSize: 14),
      ),
      const SizedBox(height: 20),
      GradientButton(
        label: 'Keep Editing',
        onPressed: () => Navigator.of(context).pop(false),
      ),
      const SizedBox(height: 6),
      AdminLink(
        label: 'Discard',
        onPressed: () => Navigator.of(context).pop(true),
      ),
    ],
  );
}
