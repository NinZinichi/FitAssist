import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../data/auth_providers.dart';
import '../domain/auth_repository.dart';
import '../domain/pin_lock.dart';
import '../domain/pin_rules.dart';
import 'verify_code_screen.dart';
import 'widgets/auth_page.dart';
import 'widgets/pin_keypad.dart';

/// Enter the PIN (mockup 02C). No Back and no Log out (SPEC section 2):
/// only the keypad and "Forgot PIN?".
class EnterPinScreen extends ConsumerStatefulWidget {
  const EnterPinScreen({super.key});

  @override
  ConsumerState<EnterPinScreen> createState() => _EnterPinScreenState();
}

class _EnterPinScreenState extends ConsumerState<EnterPinScreen> {
  String _pin = '';
  bool _busy = false;
  bool _sending = false;
  String? _error;

  /// Time left in a wait; zero = no wait.
  Duration _waitLeft = Duration.zero;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _checkWait();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  PinLock get _lock => ref.read(pinLockProvider);

  Future<void> _checkWait() async {
    final left = await _lock.waitLeft();
    if (mounted) _startWait(left);
  }

  /// Grays the keypad and counts down; reads the phone's counter again
  /// each second so the countdown stays right.
  void _startWait(Duration left) {
    _timer?.cancel();
    setState(() => _waitLeft = left);
    if (left <= Duration.zero) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final now = await _lock.waitLeft();
      if (!mounted) return;
      setState(() => _waitLeft = now);
      if (now <= Duration.zero) _timer?.cancel();
    });
  }

  bool get _waiting => _waitLeft > Duration.zero;

  void _digit(String d) {
    if (_busy || _pin.length >= PinRules.length) return;
    setState(() {
      _error = null;
      _pin += d;
    });
    if (_pin.length == PinRules.length) _submit();
  }

  void _delete() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _clear() => setState(() => _pin = '');

  Future<void> _submit() async {
    if (_pin.length < PinRules.length) {
      setState(() => _error = 'Please enter your 6-digit PIN.');
      return;
    }
    setState(() => _busy = true);
    final result = await _lock.enter(_pin);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pin = '';
      _error = switch (result) {
        PinRight() || PinLocked() => null,
        PinWrong() => 'Wrong PIN. Try again.',
        PinWait() => null,
      };
    });
    if (result is PinWait) _startWait(result.left);
    // PinRight: the screen map moves on by itself.
  }

  /// Forgot PIN (or locked): email a code, then go to the code screen.
  Future<void> _sendCode() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final auth = ref.read(authRepositoryProvider);
    try {
      await auth.sendPinCode();
      if (!mounted) return;
      context.push(
        AppRoutes.pinCode,
        extra: VerifyCodeArgs(
          email: auth.currentEmail ?? '',
          purpose: CodePurpose.forgotPin,
        ),
      );
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static String _clock(Duration d) {
    final s = (d.inMilliseconds / 1000).ceil();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final locked = ref.watch(pinLockProvider).isLocked;

    return PopScope(
      canPop: false,
      child: AuthPage(
        title: 'Enter Account PIN',
        subtitle:
            'Enter your 6-digit security PIN to continue to your '
            'dashboard.',
        children: locked ? _lockedView() : _keypadView(),
      ),
    );
  }

  List<Widget> _lockedView() => [
    const FormMessage(
      'Your PIN is locked after too many wrong tries. '
      'We will email you a 6-digit code so you can set a new PIN.',
    ),
    const SizedBox(height: 18),
    if (_error != null) ...[FormMessage(_error!), const SizedBox(height: 14)],
    GradientButton(
      label: 'Email Me a Code',
      busy: _sending,
      onPressed: _sendCode,
    ),
  ];

  /// The one message under the keypad (or nothing).
  Widget _message() {
    // After the 7th wrong PIN: one last try (SPEC section 2).
    final lastTry = ref.read(pinLockProvider).wrongCount == PinRules.lockAt - 1;
    if (_waiting) {
      return FormMessage(
        'Too many wrong tries. Try again in ${_clock(_waitLeft)}.'
        '${lastTry ? ' The next wrong PIN locks it.' : ''}',
        key: const Key('pin-wait'),
      );
    }
    if (_error != null) return FormMessage(_error!);
    if (lastTry) {
      return const FormMessage(
        'Last try: one more wrong PIN locks it.',
        key: Key('pin-last-try'),
      );
    }
    return const SizedBox.shrink();
  }

  List<Widget> _keypadView() => [
    PinField(
      key: const Key('pin-field'),
      label: '6-Digit PIN',
      length: _pin.length,
      hasError: _error != null,
    ),
    const SizedBox(height: 18),
    PinKeypad(
      enabled: !_waiting && !_busy,
      onDigit: _digit,
      onDelete: _delete,
      onClear: _clear,
    ),
    const SizedBox(height: 18),
    // One message space with a fixed height, so the buttons below never
    // move (a tap on "Unlock Account" must not land on "Forgot PIN?").
    SizedBox(
      key: const Key('pin-message-space'),
      height: 84,
      child: Align(alignment: Alignment.topCenter, child: _message()),
    ),
    GradientButton(
      label: 'Unlock Account',
      busy: _busy,
      onPressed: _waiting ? null : _submit,
    ),
    const SizedBox(height: 10),
    Center(
      child: TextButton(
        onPressed: _sending ? null : _sendCode,
        child: const Text(
          'Forgot PIN?',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.glowTextMuted,
          ),
        ),
      ),
    ),
  ];
}
