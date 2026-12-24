import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../auth/data/auth_providers.dart';
import '../../auth/domain/auth_repository.dart';
import '../../auth/domain/auth_validators.dart';
import '../../auth/domain/contact_number.dart';
import '../../auth/domain/password_rules.dart';
import '../../auth/presentation/sign_up_screen.dart' show PhoneNumberFormatter;
import '../../auth/presentation/verify_code_screen.dart';
import '../../auth/presentation/widgets/auth_page.dart';
import '../../auth/presentation/widgets/code_input.dart';
import '../../auth/presentation/widgets/password_rules_card.dart';
import '../../onboarding/presentation/widgets/choice_widgets.dart';
import '../data/profile_providers.dart';
import 'profile_dialogs.dart';
import 'widgets/profile_widgets.dart';

/// Account & Personal Info (mockup 13A; no username, SPEC section 2):
/// names and contact number, plus buttons to change email and password and,
/// at the bottom, Delete My Account.
class AccountInfoScreen extends ConsumerStatefulWidget {
  const AccountInfoScreen({super.key});

  @override
  ConsumerState<AccountInfoScreen> createState() => _AccountInfoScreenState();
}

class _AccountInfoScreenState extends ConsumerState<AccountInfoScreen> {
  late final _p = ref.read(profileControllerProvider).profile;
  late final _first = TextEditingController(text: _p?.firstName ?? '');
  late final _middle = TextEditingController(text: _p?.middleName ?? '');
  late final _last = TextEditingController(text: _p?.lastName ?? '');
  late final _contact = TextEditingController(text: _p?.contactShown ?? '');
  late final String _original = _now;
  bool _tried = false;
  bool _busy = false;
  bool _saved = false;
  String? _error;

  String get _now =>
      [_first, _middle, _last, _contact].map((c) => c.text.trim()).join('|');
  bool get _changed => !_saved && _now != _original;

  String? get _firstError =>
      AuthValidators.requiredName(_first.text, 'first name');
  String? get _middleError => AuthValidators.optionalName(_middle.text);
  String? get _lastError =>
      AuthValidators.requiredName(_last.text, 'last name');
  String? get _contactError => ContactNumber.error(_contact.text);

  @override
  void dispose() {
    for (final c in [_first, _middle, _last, _contact]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _tried = true;
      _error = null;
    });
    if ([
      _firstError,
      _middleError,
      _lastError,
      _contactError,
    ].any((e) => e != null)) {
      return;
    }
    if (!_changed) {
      context.pop();
      return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(profileControllerProvider)
          .save(
            (repo) => repo.saveAccount(
              firstName: _first.text,
              middleName: _middle.text,
              lastName: _last.text,
              contact: ContactNumber.digits(_contact.text),
            ),
          );
      _saved = true;
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Changes saved.')));
      context.pop();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(profileControllerProvider);
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await confirmDiscard(context)) {
          _saved = true;
          navigator.pop();
        }
      },
      child: AuthPage(
        title: 'Account & Personal Info',
        onBack: () => Navigator.of(context).maybePop(),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LabeledField(
                  label: 'First Name',
                  controller: _first,
                  fieldKey: const Key('first-name'),
                  textCapitalization: TextCapitalization.words,
                  error: _tried ? _firstError : null,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LabeledField(
                  label: 'Middle Name',
                  optional: true,
                  controller: _middle,
                  fieldKey: const Key('middle-name'),
                  textCapitalization: TextCapitalization.words,
                  error: _tried ? _middleError : null,
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: 'Last Name',
            controller: _last,
            fieldKey: const Key('last-name'),
            textCapitalization: TextCapitalization.words,
            error: _tried ? _lastError : null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: 'Contact Number',
            hint: '09XX-XXX-XXXX',
            controller: _contact,
            fieldKey: const Key('contact'),
            keyboardType: TextInputType.phone,
            inputFormatters: [PhoneNumberFormatter()],
            error: _tried ? _contactError : null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          if (_error != null) ...[
            FormMessage(_error!),
            const SizedBox(height: 12),
          ],
          GradientButton(
            key: const Key('save-account'),
            label: 'Save Changes',
            busy: _busy,
            onPressed: _save,
          ),
          const SizedBox(height: 28),
          const SectionLabel('Sign-in'),
          const SizedBox(height: 10),
          InfoCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Email Address',
                  style: TextStyle(
                    color: AppColors.glowTextMuted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) => Text(
                    controller.profile?.email ?? '',
                    key: const Key('account-email'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SecondaryButton(
                  key: const Key('change-email'),
                  label: 'Change Email',
                  onPressed: () => context.push(AppRoutes.profileEmail),
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  key: const Key('change-password'),
                  label: 'Change Password',
                  onPressed: () => context.push(AppRoutes.profilePassword),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          SecondaryButton(
            key: const Key('delete-account'),
            danger: true,
            label: 'Delete My Account',
            onPressed: () => context.push(AppRoutes.profileDelete),
          ),
        ],
      ),
    );
  }
}

/// Change password: current password, then a new Strong one, typed twice.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _tried = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? get _currentError =>
      _current.text.isEmpty ? 'Enter your current password' : null;
  String? get _passwordError {
    final e = PasswordCheck(_password.text).error;
    if (e != null) return e;
    if (_password.text == _current.text) {
      return 'Your new password must be different from the old one.';
    }
    return null;
  }

  String? get _confirmError =>
      AuthValidators.confirmPassword(_password.text, _confirm.text);

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _tried = true;
      _error = null;
    });
    if (_currentError != null ||
        _passwordError != null ||
        _confirmError != null) {
      return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(authRepositoryProvider)
          .changePassword(_current.text, _password.text);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Password changed.')),
      );
      context.pop();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Change Password',
      onBack: () => context.pop(),
      children: [
        LabeledField(
          label: 'Current Password',
          controller: _current,
          fieldKey: const Key('current-password'),
          obscure: true,
          autofillHints: const [AutofillHints.password],
          error: _tried ? _currentError : null,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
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
        if (_error != null) ...[
          FormMessage(_error!),
          const SizedBox(height: 14),
        ],
        GradientButton(
          key: const Key('save-password'),
          label: 'Save Password',
          busy: _busy,
          onPressed: _submit,
        ),
      ],
    );
  }
}

/// Change email: type the new address, then the 6-digit code sent to it.
/// When Supabase's "secure email change" is on, a code also goes to the
/// current address; then that one is asked next.
class ChangeEmailScreen extends ConsumerStatefulWidget {
  const ChangeEmailScreen({super.key});

  @override
  ConsumerState<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

enum _EmailStage { typeEmail, newCode, oldCode }

class _ChangeEmailScreenState extends ConsumerState<ChangeEmailScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  _EmailStage _stage = _EmailStage.typeEmail;
  late final String _oldEmail =
      ref.read(authRepositoryProvider).currentEmail ?? '';
  String _newEmail = '';

  /// Which addresses' codes were accepted so far.
  bool _newConfirmed = false;
  bool _oldConfirmed = false;
  bool _tried = false;
  bool _busy = false;
  String? _error;
  String? _info;
  int _secondsLeft = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = VerifyCodeScreen.resendWait.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  String? get _emailError {
    final e = AuthValidators.email(_email.text);
    if (e != null) return e;
    if (_email.text.trim().toLowerCase() == _oldEmail.toLowerCase()) {
      return 'This is already your email.';
    }
    return null;
  }

  Future<void> _sendCode() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _tried = true;
      _error = null;
    });
    if (_emailError != null) return;
    setState(() => _busy = true);
    final auth = ref.read(authRepositoryProvider);
    try {
      final email = _email.text.trim();
      if (await auth.isEmailTaken(email)) {
        throw const AuthFailure(AuthMessages.emailTakenForChange);
      }
      await auth.startEmailChange(email);
      if (!mounted) return;
      _newEmail = email;
      _newConfirmed = false;
      _oldConfirmed = false;
      _code.clear();
      setState(() => _stage = _EmailStage.newCode);
      _startTimer();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final problem = AuthValidators.code(_code.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final auth = ref.read(authRepositoryProvider);
    // Either code may be typed first (Gmail often shows both emails in one
    // conversation): try the address this step asks for, then the other
    // one that is not confirmed yet.
    final first = _stage == _EmailStage.newCode ? _newEmail : _oldEmail;
    final tries = [
      first,
      if (first == _newEmail && !_oldConfirmed) _oldEmail,
      if (first == _oldEmail && !_newConfirmed) _newEmail,
    ];
    try {
      bool? done;
      AuthFailure? failure;
      for (final address in tries) {
        try {
          done = await auth.verifyEmailChange(address, _code.text);
          if (address == _newEmail) {
            _newConfirmed = true;
          } else {
            _oldConfirmed = true;
          }
          break;
        } on AuthFailure catch (e) {
          failure ??= e;
        }
      }
      if (done == null) throw failure!;
      if (!mounted) return;
      if (!done) {
        _code.clear();
        setState(
          () => _stage = _newConfirmed
              ? _EmailStage.oldCode
              : _EmailStage.newCode,
        );
        return;
      }
      await ref.read(profileControllerProvider).refresh();
      // The sign-in changed: let the screen map finish reacting before
      // leaving, or it can put this screen back.
      await WidgetsBinding.instance.endOfFrame;
      messenger.showSnackBar(
        SnackBar(content: Text('Email changed to $_newEmail.')),
      );
      if (mounted) context.pop();
    } on AuthFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _code.clear();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _error = null;
      _info = null;
    });
    try {
      await ref.read(authRepositoryProvider).resendEmailChange(_newEmail);
      if (!mounted) return;
      _startTimer();
      setState(() => _info = 'New code sent. Use the newest email.');
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _back() {
    if (_stage == _EmailStage.typeEmail) {
      context.pop();
    } else {
      // Nothing changed yet; the old email still works.
      setState(() {
        _stage = _EmailStage.typeEmail;
        _error = null;
        _info = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final typing = _stage == _EmailStage.typeEmail;
    return PopScope(
      canPop: typing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AuthPage(
        title: typing ? 'Change Email' : 'Enter Email Code',
        subtitle: switch (_stage) {
          _EmailStage.typeEmail =>
            'Your email stays $_oldEmail until you type the 6-digit code '
                'we send to the new address.',
          _EmailStage.newCode when _oldConfirmed =>
            'One more step: type the code we sent to your new email, '
                '$_newEmail.',
          _EmailStage.newCode =>
            'We sent a 6-digit code to $_newEmail. Your current email '
                'may get one too: type either code first. '
                'It can take a minute; check Spam too.',
          _EmailStage.oldCode =>
            'One more step: we also sent a code to your current email, '
                '$_oldEmail. Type that code here.',
        },
        onBack: _back,
        children: [
          if (typing) ...[
            LabeledField(
              label: 'New Email Address',
              hint: 'you@email.com',
              controller: _email,
              fieldKey: const Key('new-email'),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              error: _tried ? _emailError : null,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _sendCode(),
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[
              FormMessage(_error!),
              const SizedBox(height: 14),
            ],
            GradientButton(
              key: const Key('send-email-code'),
              label: 'Send Code',
              busy: _busy,
              onPressed: _sendCode,
            ),
          ] else ...[
            CodeInput(
              key: ValueKey(_stage),
              controller: _code,
              hasError: _error != null,
              onCompleted: (_) => _confirm(),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              FormMessage(_error!),
              const SizedBox(height: 16),
            ],
            if (_info != null) ...[
              FormMessage(_info!, isError: false),
              const SizedBox(height: 16),
            ],
            GradientButton(
              key: const Key('confirm-email-code'),
              label: 'Confirm',
              busy: _busy,
              onPressed: _confirm,
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: _secondsLeft > 0 ? null : _resend,
                child: Text(
                  _secondsLeft > 0
                      ? 'Resend code in $_secondsLeft s'
                      : 'Resend code',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _secondsLeft > 0 ? AppColors.glowTextFaint : null,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
