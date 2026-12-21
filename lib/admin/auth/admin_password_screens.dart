import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/domain/auth_validators.dart';
import '../../features/auth/domain/password_rules.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/auth/presentation/widgets/password_rules_card.dart';
import '../admin_router.dart';
import 'admin_card.dart';
import 'admin_code_form.dart';

/// Forgot password: the email, then the 6-digit code. After a right code
/// the screen map opens [AdminNewPasswordScreen] by itself.
class AdminForgotPasswordScreen extends ConsumerStatefulWidget {
  const AdminForgotPasswordScreen({super.key, this.email});

  /// Filled in from the login screen, if typed there.
  final String? email;

  @override
  ConsumerState<AdminForgotPasswordScreen> createState() =>
      _AdminForgotPasswordScreenState();
}

class _AdminForgotPasswordScreenState
    extends ConsumerState<AdminForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email ?? '');
  bool _tried = false;
  bool _busy = false;
  bool _codeSent = false;
  String? _serverError;

  AuthRepository get _auth => ref.read(authRepositoryProvider);

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() {
      _tried = true;
      _serverError = null;
    });
    if (AuthValidators.email(_email.text) != null) return;
    setState(() => _busy = true);
    try {
      await _auth.sendResetCode(_email.text);
      if (mounted) setState(() => _codeSent = true);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _serverError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_codeSent) {
      final email = _email.text.trim();
      return AdminCodeForm(
        title: 'Enter Reset Code',
        subtitle:
            'If an account uses $email, we sent it a 6-digit code. '
            'It can take a minute; check Spam too.',
        onCode: (code) => _auth.verifyResetCode(email, code),
        onResend: () => _auth.sendResetCode(email),
        onBack: () => setState(() => _codeSent = false),
      );
    }
    return AdminCard(
      title: 'Reset Password',
      subtitle: "Enter your admin email. We'll send you a 6-digit code.",
      children: [
        LabeledField(
          label: 'Admin Email',
          hint: 'you@email.com',
          controller: _email,
          fieldKey: const Key('email'),
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.done,
          error: _tried ? AuthValidators.email(_email.text) : null,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _send(),
        ),
        const SizedBox(height: 20),
        if (_serverError != null) ...[
          FormMessage(_serverError!),
          const SizedBox(height: 14),
        ],
        GradientButton(label: 'Send Code', busy: _busy, onPressed: _send),
        const SizedBox(height: 10),
        AdminLink(
          label: 'Back to Sign In',
          onPressed: () => context.go(AdminRoutes.login),
        ),
      ],
    );
  }
}

/// Choose a new password after a right code. Cancel signs out.
class AdminNewPasswordScreen extends ConsumerStatefulWidget {
  const AdminNewPasswordScreen({super.key});

  @override
  ConsumerState<AdminNewPasswordScreen> createState() =>
      _AdminNewPasswordScreenState();
}

class _AdminNewPasswordScreenState
    extends ConsumerState<AdminNewPasswordScreen> {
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
    if (_busy) return;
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
    return AdminCard(
      title: 'New Password',
      subtitle: ref.read(authRepositoryProvider).isChoosingFirstPassword
          ? 'Welcome! Replace the default password with your own.'
          : 'Code accepted. Choose your new password.',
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
        const SizedBox(height: 10),
        AdminLink(
          label: 'Cancel',
          onPressed: () => ref.read(authRepositoryProvider).cancelReset(),
        ),
      ],
    );
  }
}
