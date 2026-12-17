import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/labeled_field.dart';
import '../data/auth_providers.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_validators.dart';
import '../domain/password_rules.dart';
import 'widgets/auth_page.dart';
import 'widgets/password_rules_card.dart';

/// Forgot password, step 3: choose a new password (after a correct code).
/// Saving moves to home by itself; Back cancels and signs out.
class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({super.key});

  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends ConsumerState<NewPasswordScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _tried = false;
  bool _busy = false;
  String? _serverError;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? get _passwordError => PasswordCheck(_password.text).error;
  String? get _confirmError =>
      AuthValidators.confirmPassword(_password.text, _confirm.text);

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _tried = true;
      _serverError = null;
    });
    if (_passwordError != null || _confirmError != null) return;

    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).setNewPassword(_password.text);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _serverError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'New Password',
      subtitle: 'Code accepted. Choose your new password.',
      onBack: () => ref.read(authRepositoryProvider).cancelReset(),
      children: [
        LabeledField(
          label: 'New Password',
          hint: 'Create password',
          controller: _password,
          fieldKey: const Key('password'),
          obscure: true,
          autofillHints: const [AutofillHints.newPassword],
          error: _tried ? _passwordError : null,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        PasswordRulesCard(password: _password.text),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Confirm Password',
          hint: 'Re-enter password',
          controller: _confirm,
          fieldKey: const Key('confirm-password'),
          obscure: true,
          textInputAction: TextInputAction.done,
          error: _tried ? _confirmError : null,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 20),
        if (_serverError != null) ...[
          FormMessage(_serverError!),
          const SizedBox(height: 14),
        ],
        GradientButton(label: 'Save Password', busy: _busy, onPressed: _submit),
      ],
    );
  }
}
