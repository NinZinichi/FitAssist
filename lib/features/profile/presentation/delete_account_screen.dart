import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../auth/data/auth_providers.dart';
import '../../auth/domain/auth_repository.dart';
import '../../auth/presentation/widgets/auth_page.dart';
import '../../onboarding/data/onboarding_providers.dart';
import '../../workout/data/workout_providers.dart';
import '../data/phone_files.dart';
import '../domain/delete_account.dart';
import 'profile_dialogs.dart';
import 'widgets/profile_widgets.dart';

/// Delete My Account (SPEC section 2): what goes, the password, then a last
/// Yes/No. Afterwards the screen map goes to Welcome.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _password = TextEditingController();
  bool _tried = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _tried = true;
      _error = null;
    });
    if (_password.text.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Delete your account?',
      message: 'Everything in it will be deleted. This cannot be undone.',
      confirmLabel: 'Delete',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await deleteMyAccount(
        password: _password.text,
        auth: ref.read(authRepositoryProvider),
        pin: ref.read(pinLockProvider),
        signUp: ref.read(signUpFlowProvider),
        workout: ref.read(workoutControllerProvider),
        clearFiles: ref.read(clearTemporaryFilesProvider),
      );
      messenger.showSnackBar(
        const SnackBar(content: Text('Your account has been deleted.')),
      );
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: AuthPage(
        title: 'Delete My Account',
        onBack: () {
          if (!_busy) context.pop();
        },
        children: [
          const InfoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'This deletes everything in your account:',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 10),
                Text(
                  '•  Your profile and photo\n'
                  '•  Your weight, goal and daily targets\n'
                  '•  Your food logs and workouts\n'
                  '•  Your reports and coach chats',
                  style: TextStyle(color: AppColors.glowTextMuted, height: 1.6),
                ),
                SizedBox(height: 10),
                Text(
                  'This cannot be undone.',
                  style: TextStyle(
                    color: AppColors.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          LabeledField(
            label: 'Your Password',
            controller: _password,
            fieldKey: const Key('delete-password'),
            obscure: true,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            error: _tried && _password.text.isEmpty
                ? 'Enter your password'
                : null,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 20),
          if (_error != null) ...[
            FormMessage(_error!),
            const SizedBox(height: 14),
          ],
          SecondaryButton(
            key: const Key('confirm-delete-account'),
            danger: true,
            label: _busy ? 'Deleting…' : 'Delete My Account',
            onPressed: _busy ? null : _submit,
          ),
        ],
      ),
    );
  }
}
