import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/domain/auth_validators.dart';
import '../../features/auth/domain/password_rules.dart';
import '../../features/auth/domain/pin_lock.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/auth/presentation/widgets/code_input.dart';
import '../../features/auth/presentation/widgets/password_rules_card.dart';
import '../auth/admin_card.dart' show AdminLink;
import '../auth/admin_code_form.dart' show AdminCodeForm;
import '../foods/food_form_parts.dart' show adminMuted;
import '../shell/admin_widgets.dart';

Future<bool> _open(BuildContext context, Widget dialog) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => dialog,
    ) ==
    true;

/// Each returns true when it was changed.
Future<bool> showChangePassword(BuildContext context) =>
    _open(context, const _PasswordDialog());
Future<bool> showChangeEmail(BuildContext context) =>
    _open(context, const _EmailDialog());
Future<bool> showChangePin(BuildContext context) =>
    _open(context, const _PinDialog());

/// What the three windows share: waiting, problems, Cancel.
abstract class _DialogState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {
  bool busy = false;
  String? problem;

  AuthRepository get auth => ref.read(authRepositoryProvider);

  /// Runs a step; a problem is shown in the window.
  Future<void> run(Future<void> Function() step) async {
    if (busy) return;
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await step();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void close(bool changed) {
    if (mounted) Navigator.of(context).pop(changed);
  }

  List<Widget> get problemBox => [
    if (problem != null) ...[FormMessage(problem!), const SizedBox(height: 14)],
  ];

  Widget get cancelLink =>
      AdminLink(label: 'Cancel', onPressed: busy ? null : () => close(false));
}

/// Current password, then a new Strong one, typed twice.
class _PasswordDialog extends ConsumerStatefulWidget {
  const _PasswordDialog();

  @override
  ConsumerState<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends _DialogState<_PasswordDialog> {
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _tried = false;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? get _currentError =>
      _current.text.isEmpty ? 'Enter your current password' : null;
  String? get _passwordError =>
      PasswordCheck(_password.text).error ??
      (_password.text == _current.text
          ? 'Your new password must be different from the old one.'
          : null);
  String? get _confirmError =>
      AuthValidators.confirmPassword(_password.text, _confirm.text);

  Future<void> _submit() async {
    setState(() => _tried = true);
    if ((_currentError ?? _passwordError ?? _confirmError) != null) return;
    await run(() async {
      await auth.changePassword(_current.text, _password.text);
      close(true);
    });
  }

  void _edited(String _) => setState(() {});

  @override
  Widget build(BuildContext context) => AdminDialog(
    title: 'Change Password',
    busy: busy,
    children: [
      LabeledField(
        label: 'Current Password',
        controller: _current,
        fieldKey: const Key('current-password'),
        obscure: true,
        autofillHints: const [AutofillHints.password],
        error: _tried ? _currentError : null,
        onChanged: _edited,
      ),
      const SizedBox(height: 14),
      LabeledField(
        label: 'New Password',
        controller: _password,
        fieldKey: const Key('password'),
        obscure: true,
        autofillHints: const [AutofillHints.newPassword],
        error: _tried ? _passwordError : null,
        onChanged: _edited,
      ),
      const SizedBox(height: 10),
      PasswordRulesCard(password: _password.text),
      const SizedBox(height: 14),
      LabeledField(
        label: 'Confirm Password',
        controller: _confirm,
        fieldKey: const Key('confirm-password'),
        obscure: true,
        textInputAction: TextInputAction.done,
        error: _tried ? _confirmError : null,
        onChanged: _edited,
        onSubmitted: (_) => _submit(),
      ),
      const SizedBox(height: 20),
      ...problemBox,
      GradientButton(
        key: const Key('save-password'),
        label: 'Save Password',
        busy: busy,
        onPressed: _submit,
      ),
      const SizedBox(height: 6),
      cancelLink,
    ],
  );
}

/// The new address, then the 6-digit codes: one is sent to the new address
/// and one to the current address. Either may be typed first.
class _EmailDialog extends ConsumerStatefulWidget {
  const _EmailDialog();

  @override
  ConsumerState<_EmailDialog> createState() => _EmailDialogState();
}

class _EmailDialogState extends _DialogState<_EmailDialog> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  late final String _old = auth.currentEmail ?? '';

  /// The address asked for; null = still typing it.
  String? _new;

  /// The addresses whose code was right.
  final _confirmed = <String>{};
  bool _tried = false;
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

  String? get _emailError =>
      AuthValidators.email(_email.text) ??
      (_email.text.trim().toLowerCase() == _old.toLowerCase()
          ? 'This is already your email.'
          : null);

  void _startTimer() {
    _timer?.cancel();
    _secondsLeft = AdminCodeForm.resendWait;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  Future<void> _send() async {
    setState(() => _tried = true);
    if (_emailError != null) return;
    await run(() async {
      final email = _email.text.trim();
      if (await auth.isEmailTaken(email)) {
        throw const AuthFailure(AuthMessages.emailTakenForChange);
      }
      await auth.startEmailChange(email);
      if (!mounted) return;
      setState(() {
        _new = email;
        _confirmed.clear();
        _code.clear();
        _info = null;
        _startTimer();
      });
    });
  }

  Future<void> _confirm() async {
    final wrong = AuthValidators.code(_code.text);
    if (wrong != null) {
      setState(() => problem = wrong);
      return;
    }
    _info = null;
    await run(() async {
      // The code does not say which address it was sent to: try both.
      AuthFailure? failure;
      for (final address in [_new!, _old]) {
        if (_confirmed.contains(address)) continue;
        try {
          final done = await auth.verifyEmailChange(address, _code.text);
          if (done) return close(true);
          if (!mounted) return;
          setState(() {
            _confirmed.add(address);
            _code.clear();
          });
          return;
        } on AuthFailure catch (e) {
          failure ??= e;
        }
      }
      _code.clear();
      throw failure!;
    });
  }

  Future<void> _resend() => run(() async {
    await auth.resendEmailChange(_new!);
    if (!mounted) return;
    setState(() {
      _info = 'New code sent. Use the newest email.';
      _startTimer();
    });
  });

  @override
  Widget build(BuildContext context) {
    final to = _new;
    if (to == null) {
      return AdminDialog(
        title: 'Change Email',
        busy: busy,
        children: [
          Text(
            'Your email stays $_old until you type the 6-digit codes we send '
            'to your new and your current email.',
            style: adminMuted,
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: 'New Email Address',
            hint: 'you@email.com',
            controller: _email,
            fieldKey: const Key('new-email'),
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            error: _tried ? _emailError : null,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 20),
          ...problemBox,
          GradientButton(
            key: const Key('send-email-code'),
            label: 'Send Codes',
            busy: busy,
            onPressed: _send,
          ),
          const SizedBox(height: 6),
          cancelLink,
        ],
      );
    }
    final left = _confirmed.contains(to) ? _old : to;
    return AdminDialog(
      title: 'Enter Email Codes',
      busy: busy,
      children: [
        Text(
          _confirmed.isEmpty
              ? 'We sent a 6-digit code to $to and another one to $_old. Type '
                    'either code first. It can take a minute; check Spam too.'
              : 'One more step: type the code we sent to $left.',
          style: adminMuted,
        ),
        const SizedBox(height: 18),
        CodeInput(
          key: ValueKey(_confirmed.length),
          controller: _code,
          hasError: problem != null,
          onCompleted: (_) => _confirm(),
        ),
        const SizedBox(height: 16),
        ...problemBox,
        if (_info != null) ...[
          FormMessage(_info!, isError: false),
          const SizedBox(height: 14),
        ],
        GradientButton(
          key: const Key('confirm-email-code'),
          label: 'Confirm',
          busy: busy,
          onPressed: _confirm,
        ),
        const SizedBox(height: 6),
        AdminLink(
          label: _secondsLeft > 0
              ? 'Resend codes in $_secondsLeft s'
              : 'Resend codes',
          onPressed: _secondsLeft > 0 || busy ? null : _resend,
        ),
        cancelLink,
      ],
    );
  }
}

/// The current PIN, then a new one, typed twice. Too many wrong tries close
/// the window and lock the page: its PIN screen has the wait and Forgot PIN.
class _PinDialog extends ConsumerStatefulWidget {
  const _PinDialog();

  @override
  ConsumerState<_PinDialog> createState() => _PinDialogState();
}

enum _PinStep { current, first, again }

class _PinDialogState extends _DialogState<_PinDialog> {
  final _digits = TextEditingController();
  _PinStep _step = _PinStep.current;
  String _first = '';

  @override
  void dispose() {
    _digits.dispose();
    super.dispose();
  }

  void _next(_PinStep step, [String? why]) {
    if (!mounted) return;
    setState(() {
      _step = step;
      problem = why;
      _digits.clear();
    });
  }

  Future<void> _completed(String typed) async {
    if (busy) return;
    switch (_step) {
      case _PinStep.current:
        await run(() => _check(typed));
      case _PinStep.first:
        _first = typed;
        _next(_PinStep.again);
      case _PinStep.again when typed != _first:
        _next(_PinStep.first, "The PINs don't match. Choose it again.");
      case _PinStep.again:
        await run(() async {
          try {
            await ref.read(pinLockProvider).setPin(typed);
          } catch (_) {
            _next(_PinStep.first);
            throw const AuthFailure(
              'Could not save the PIN. Please try again.',
            );
          }
          close(true);
        });
    }
  }

  Future<void> _check(String typed) async {
    final pin = ref.read(pinLockProvider);
    // Another tab may have changed the PIN or used up tries.
    try {
      await pin.load();
    } catch (_) {
      // Unreadable: the notes already in memory are used.
    }
    if (!pin.hasPin) {
      // Removed from the browser: the password is needed again.
      await auth.signOut();
      return;
    }
    switch (await pin.enter(typed)) {
      case PinRight():
        _next(_PinStep.first);
      case PinWrong():
        _next(_PinStep.current, 'Wrong PIN. Try again.');
      case PinWait() || PinLocked():
        close(false);
        pin.lockNow();
    }
  }

  @override
  Widget build(BuildContext context) => AdminDialog(
    title: 'Change PIN',
    busy: busy,
    children: [
      Text(switch (_step) {
        _PinStep.current => 'First, type your current 6-digit PIN.',
        _PinStep.first => 'Type your new 6-digit PIN.',
        _PinStep.again => 'Type the same 6 digits again.',
      }, style: adminMuted),
      const SizedBox(height: 18),
      CodeInput(
        key: ValueKey(_step),
        controller: _digits,
        obscure: true,
        hasError: problem != null,
        onCompleted: _completed,
      ),
      const SizedBox(height: 16),
      ...problemBox,
      cancelLink,
    ],
  );
}
