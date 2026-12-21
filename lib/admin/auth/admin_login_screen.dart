import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/domain/auth_validators.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../admin_router.dart';
import 'admin_card.dart';

/// Admin login: email and password. No sign-up (SPEC section 9).
/// When it works, the PIN comes next by itself.
class AdminLoginScreen extends ConsumerStatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  ConsumerState<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends ConsumerState<AdminLoginScreen> {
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
    if (_busy) return;
    setState(() {
      _tried = true;
      _serverError = null;
    });
    if (_emailError != null || _passwordError != null) return;

    setState(() => _busy = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .signIn(_email.text, _password.text);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _serverError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      title: 'FitAssist Admin',
      children: [
        LabeledField(
          label: 'Admin Email',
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
        GradientButton(
          label: 'Sign In',
          icon: Icons.login_rounded,
          busy: _busy,
          onPressed: _submit,
        ),
        const SizedBox(height: 10),
        AdminLink(
          label: 'Forgot your password?',
          onPressed: () =>
              context.go(AdminRoutes.forgotPassword, extra: _email.text.trim()),
        ),
      ],
    );
  }
}
