import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/step_progress.dart';
import '../data/auth_providers.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_validators.dart';
import '../domain/contact_number.dart';
import '../domain/password_rules.dart';
import 'verify_code_screen.dart';
import 'widgets/auth_page.dart';
import 'widgets/password_rules_card.dart';

/// Mockup 02: Create Account (Step 1 of 7). No username (SPEC).
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _first = TextEditingController();
  final _middle = TextEditingController();
  final _last = TextEditingController();
  final _contact = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  /// Errors show only after the first tap on Continue.
  bool _tried = false;
  bool _busy = false;
  String? _serverError;

  @override
  void dispose() {
    for (final c in [
      _first,
      _middle,
      _last,
      _contact,
      _email,
      _password,
      _confirm,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _firstError =>
      AuthValidators.requiredName(_first.text, 'first name');
  String? get _middleError => AuthValidators.optionalName(_middle.text);
  String? get _lastError =>
      AuthValidators.requiredName(_last.text, 'last name');
  String? get _contactError => ContactNumber.error(_contact.text);
  String? get _emailError => AuthValidators.email(_email.text);
  String? get _passwordError => PasswordCheck(_password.text).error;
  String? get _confirmError =>
      AuthValidators.confirmPassword(_password.text, _confirm.text);

  bool get _formOk => [
    _firstError,
    _middleError,
    _lastError,
    _contactError,
    _emailError,
    _passwordError,
    _confirmError,
  ].every((e) => e == null);

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _tried = true;
      _serverError = null;
    });
    if (!_formOk) return;

    setState(() => _busy = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .signUp(
            SignUpDetails(
              firstName: _first.text,
              middleName: _middle.text,
              lastName: _last.text,
              contactNumber: ContactNumber.digits(_contact.text),
              email: _email.text,
              password: _password.text,
            ),
          );
      if (!mounted) return;
      context.push(
        AppRoutes.verifyCode,
        extra: VerifyCodeArgs(
          email: _email.text.trim(),
          purpose: CodePurpose.signUp,
        ),
      );
    } on AuthFailure catch (e) {
      setState(() => _serverError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _show(String? error) => _tried ? error : null;

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Create Account',
      onBack: () => context.pop(),
      stepLabel: 'Step 1 of 7',
      belowTitle: const StepProgress(step: 1),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LabeledField(
                label: 'First Name',
                hint: 'First Name',
                controller: _first,
                fieldKey: const Key('first-name'),
                autofillHints: const [AutofillHints.givenName],
                textCapitalization: TextCapitalization.words,
                error: _show(_firstError),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LabeledField(
                label: 'Last Name',
                hint: 'Last Name',
                controller: _last,
                fieldKey: const Key('last-name'),
                autofillHints: const [AutofillHints.familyName],
                textCapitalization: TextCapitalization.words,
                error: _show(_lastError),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Middle Name',
          optional: true,
          hint: 'Middle Name (Optional)',
          controller: _middle,
          fieldKey: const Key('middle-name'),
          autofillHints: const [AutofillHints.middleName],
          textCapitalization: TextCapitalization.words,
          error: _show(_middleError),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Contact Number',
          hint: '09XX-XXX-XXXX',
          controller: _contact,
          fieldKey: const Key('contact'),
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          inputFormatters: [PhoneNumberFormatter()],
          error: _show(_contactError),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Email Address',
          hint: 'you@email.com',
          controller: _email,
          fieldKey: const Key('email'),
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          error: _show(_emailError),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Password',
          hint: 'Create password',
          controller: _password,
          fieldKey: const Key('password'),
          obscure: true,
          autofillHints: const [AutofillHints.newPassword],
          error: _show(_passwordError),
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
          error: _show(_confirmError),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 20),
        if (_serverError != null) ...[
          FormMessage(_serverError!),
          const SizedBox(height: 14),
        ],
        GradientButton(label: 'Continue', busy: _busy, onPressed: _submit),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Already have an account?',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            TextButton(
              onPressed: () => context.pushReplacement(AppRoutes.logIn),
              child: const Text(
                'Log In',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Types the dashes for you: 09171234567 -> 0917-123-4567.
class PhoneNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = ContactNumber.format(newValue.text);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
