import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/labeled_field.dart';
import '../data/auth_providers.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_validators.dart';
import 'verify_code_screen.dart';
import 'widgets/auth_page.dart';

/// Mockup 02B: Log In, with email only (no username).
/// When it works, the screen map moves to home by itself.
class LogInScreen extends ConsumerStatefulWidget {
  const LogInScreen({super.key});

  @override
  ConsumerState<LogInScreen> createState() => _LogInScreenState();
}

class _LogInScreenState extends ConsumerState<LogInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _tried = false;
  bool _busy = false;
  String? _serverError;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String? get _emailError => AuthValidators.email(_email.text);
  String? get _passwordError =>
      _password.text.isEmpty ? 'Enter your password' : null;

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _tried = true;
      _serverError = null;
    });
    if (_emailError != null || _passwordError != null) return;

    setState(() => _busy = true);
    try {
      final result = await ref
          .read(authRepositoryProvider)
          .signIn(_email.text, _password.text);
      if (!mounted) return;
      if (result == SignInResult.needsCode) {
        context.push(
          AppRoutes.verifyCode,
          extra: VerifyCodeArgs(
            email: _email.text.trim(),
            purpose: CodePurpose.signUp,
            note: "Your email isn't confirmed yet. We sent you a new code.",
          ),
        );
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _serverError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Log In',
      onBack: () =>
          context.canPop() ? context.pop() : context.go(AppRoutes.welcome),
      children: [
        LabeledField(
          label: 'Email Address',
          hint: 'you@email.com',
          controller: _email,
          fieldKey: const Key('email'),
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          error: _tried ? _emailError : null,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Password',
          hint: 'Enter your password',
          controller: _password,
          fieldKey: const Key('password'),
          obscure: true,
          autofillHints: const [AutofillHints.password],
          textInputAction: TextInputAction.done,
          error: _tried ? _passwordError : null,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 20),
        if (_serverError != null) ...[
          FormMessage(_serverError!),
          const SizedBox(height: 14),
        ],
        GradientButton(label: 'Log In', busy: _busy, onPressed: _submit),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              "Don't have an account?",
              style: TextStyle(color: AppColors.glowTextMuted, fontSize: 13),
            ),
            TextButton(
              onPressed: () => context.pushReplacement(AppRoutes.signUp),
              child: const Text(
                'Sign Up',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        Center(
          child: TextButton(
            onPressed: () => context.push(
              AppRoutes.forgotPassword,
              extra: _email.text.trim(),
            ),
            child: const Text(
              'Forgot your password?',
              style: TextStyle(
                color: AppColors.glowTextMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
