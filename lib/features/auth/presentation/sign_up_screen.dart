import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../../core/widgets/step_progress.dart';
import '../../../core/widgets/popup.dart';
import '../../onboarding/domain/sign_up_draft.dart';
import '../../onboarding/domain/sign_up_flow.dart';
import '../data/auth_providers.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_validators.dart';
import '../domain/contact_number.dart';
import '../domain/password_rules.dart';
import 'widgets/auth_page.dart';
import 'widgets/password_rules_card.dart';

/// Mockup 02: Create Account (Step 1 of 7). No username (SPEC).
/// Continue does not make the account yet (that happens on Finish, after
/// the onboarding questions); it checks the form and asks the server
/// whether the email is already taken (Allen 2026-12-18).
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key, required this.flow});

  final SignUpFlow flow;

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  late final _first = TextEditingController(text: _d.firstName);
  late final _middle = TextEditingController(text: _d.middleName);
  late final _last = TextEditingController(text: _d.lastName);
  late final _contact = TextEditingController(text: _d.contact);
  late final _email = TextEditingController(text: _d.email);
  late final _password = TextEditingController(text: _d.password);
  late final _confirm = TextEditingController(text: _d.confirmPassword);

  SignUpDraft get _d => widget.flow.draft;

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
      final taken = await ref
          .read(authRepositoryProvider)
          .isEmailTaken(_email.text);
      if (!mounted) return;
      if (taken) {
        setState(() => _serverError = AuthMessages.emailTaken);
        return;
      }
      _keepTyped();
      widget.flow.next();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _serverError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Puts what was typed into the sign-up answers.
  void _keepTyped() => widget.flow.edit((d) {
    d.firstName = _first.text.trim();
    d.middleName = _middle.text.trim();
    d.lastName = _last.text.trim();
    d.contact = _contact.text;
    d.email = _email.text.trim();
    d.password = _password.text;
    d.confirmPassword = _confirm.text;
  });

  bool get _typedAnything => [
    _first,
    _middle,
    _last,
    _contact,
    _email,
    _password,
    _confirm,
  ].any((c) => c.text.trim().isNotEmpty);

  /// Back: leaves sign-up. Asks first when something was typed, because
  /// the answers are removed.
  Future<void> _leave() async {
    if (_typedAnything || widget.flow.draft.hasAnything) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Popup.color,
          shape: Popup.shape(24),
          title: const Text('Leave sign up?'),
          content: const Text('What you typed will be removed.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Stay'),
            ),
            TextButton(
              key: const Key('leave-sign-up'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Leave'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    await widget.flow.leave();
    if (mounted) context.go(AppRoutes.welcome);
  }

  Future<void> _toLogIn() async {
    await widget.flow.leave();
    if (!mounted) return;
    if (context.canPop()) {
      context.pushReplacement(AppRoutes.logIn);
    } else {
      context.go(AppRoutes.logIn);
    }
  }

  String? _show(String? error) => _tried ? error : null;

  @override
  Widget build(BuildContext context) {
    final page = AuthPage(
      title: 'Create Account',
      onBack: _leave,
      stepLabel: 'Step 1 of 7',
      belowTitle: const StepProgress(step: 1),
      bottom: [
        if (_serverError != null) ...[
          FormMessage(_serverError!),
          const SizedBox(height: 14),
          if (_serverError == AuthMessages.emailTaken) ...[
            SecondaryButton(label: 'Log In', onPressed: _toLogIn),
            const SizedBox(height: 14),
          ],
        ],
        GradientButton(label: 'Continue', busy: _busy, onPressed: _submit),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Already have an account?',
              style: TextStyle(color: AppColors.glowTextMuted, fontSize: 13),
            ),
            TextButton(
              onPressed: _toLogIn,
              child: const Text(
                'Log In',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ],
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
                label: 'Middle Name',
                optional: true,
                hint: 'Middle Name',
                controller: _middle,
                fieldKey: const Key('middle-name'),
                autofillHints: const [AutofillHints.middleName],
                textCapitalization: TextCapitalization.words,
                error: _show(_middleError),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Last Name',
          hint: 'Last Name',
          controller: _last,
          fieldKey: const Key('last-name'),
          autofillHints: const [AutofillHints.familyName],
          textCapitalization: TextCapitalization.words,
          error: _show(_lastError),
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
      ],
    );
    // The phone's back button leaves sign-up too (asks first).
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: page,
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
