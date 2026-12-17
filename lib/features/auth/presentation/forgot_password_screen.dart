import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/labeled_field.dart';
import '../data/auth_providers.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_validators.dart';
import 'verify_code_screen.dart';
import 'widgets/auth_page.dart';

/// Forgot password, step 1: email -> 6-digit code (SPEC section 2).
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.email});

  /// Filled in from the Log In screen, if typed there.
  final String? email;

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email ?? '');
  bool _tried = false;
  bool _busy = false;
  String? _serverError;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _tried = true;
      _serverError = null;
    });
    if (AuthValidators.email(_email.text) != null) return;

    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).sendResetCode(_email.text);
      if (!mounted) return;
      context.push(
        AppRoutes.verifyCode,
        extra: VerifyCodeArgs(
          email: _email.text.trim(),
          purpose: CodePurpose.resetPassword,
        ),
      );
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _serverError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Reset Password',
      subtitle:
          'Enter the email you signed up with. '
          "We'll send you a 6-digit code.",
      onBack: () => context.pop(),
      children: [
        LabeledField(
          label: 'Email Address',
          hint: 'you@email.com',
          controller: _email,
          fieldKey: const Key('email'),
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.done,
          error: _tried ? AuthValidators.email(_email.text) : null,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 20),
        if (_serverError != null) ...[
          FormMessage(_serverError!),
          const SizedBox(height: 14),
        ],
        GradientButton(label: 'Send Code', busy: _busy, onPressed: _submit),
      ],
    );
  }
}
