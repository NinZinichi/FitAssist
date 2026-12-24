import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../auth/data/auth_providers.dart';
import '../../auth/domain/pin_lock.dart';
import '../../auth/domain/pin_rules.dart';
import '../../auth/presentation/widgets/auth_page.dart';
import '../../auth/presentation/widgets/pin_keypad.dart';
import 'widgets/profile_widgets.dart';

/// Security & PIN (SPEC section 2): set up the PIN, or change it.
/// Forgot PIN stays on the Enter PIN screen (it needs the email code).
class SecurityScreen extends ConsumerWidget {
  const SecurityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pin = ref.watch(pinLockProvider);
    return ListenableBuilder(
      listenable: pin,
      builder: (context, _) => AuthPage(
        title: 'Security & PIN',
        onBack: () => context.pop(),
        children: [
          InfoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      pin.hasPin ? Icons.lock : Icons.lock_open,
                      color: AppColors.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      pin.hasPin ? 'Your PIN is set' : 'No PIN yet',
                      key: const Key('pin-status'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  pin.hasPin
                      ? 'The app asks for your 6-digit PIN when you open it '
                            'and after 5 minutes away. The PIN is only on '
                            'this phone.'
                      : 'A 6-digit PIN protects your account on this phone. '
                            'The app asks for it when you open it.',
                  style: const TextStyle(
                    color: AppColors.glowTextMuted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                if (pin.hasPin)
                  GradientButton(
                    key: const Key('change-pin'),
                    label: 'Change PIN',
                    onPressed: () => context.push(AppRoutes.profileChangePin),
                  )
                else
                  GradientButton(
                    key: const Key('set-up-pin'),
                    label: 'Set Up PIN',
                    onPressed: () => context.push(AppRoutes.pinCreate),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Forgot your PIN? Use "Forgot PIN?" on the PIN screen. '
            'We will email you a 6-digit code.',
            style: TextStyle(color: AppColors.glowTextFaint, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Change PIN, part 1: type the current PIN (same wrong-PIN rule as the
/// Enter PIN screen). When it is right, part 2 is "Choose a New PIN".
class ChangePinScreen extends ConsumerStatefulWidget {
  const ChangePinScreen({super.key});

  @override
  ConsumerState<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends ConsumerState<ChangePinScreen> {
  String _pin = '';
  bool _busy = false;
  String? _error;
  Duration _waitLeft = Duration.zero;
  Timer? _timer;

  PinLock get _lock => ref.read(pinLockProvider);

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

  Future<void> _checkWait() async {
    final left = await _lock.waitLeft();
    if (mounted && left > Duration.zero) _startWait(left);
  }

  void _startWait(Duration left) {
    _timer?.cancel();
    setState(() => _waitLeft = left);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      final next = _waitLeft - const Duration(seconds: 1);
      setState(() => _waitLeft = next > Duration.zero ? next : Duration.zero);
      if (_waitLeft == Duration.zero) t.cancel();
    });
  }

  bool get _waiting => _waitLeft > Duration.zero;

  void _digit(String d) {
    if (_busy || _waiting || _pin.length >= PinRules.length) return;
    setState(() {
      _error = null;
      _pin += d;
    });
    if (_pin.length == PinRules.length) _check();
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    final result = await _lock.enter(_pin);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pin = '';
    });
    switch (result) {
      case PinRight():
        context.pushReplacement(
          AppRoutes.pinCreate,
          extra: true, // change, not first PIN
        );
      case PinWrong():
        setState(() => _error = 'Wrong PIN. Try again.');
      case PinWait(:final left):
        setState(() => _error = 'Too many wrong PINs. Please wait.');
        _startWait(left);
      case PinLocked():
        setState(
          () => _error =
              'Your PIN is locked. Next time the app asks for it, tap '
              '"Forgot PIN?" to get an email code.',
        );
    }
  }

  static String _clock(Duration d) {
    final s = (d.inMilliseconds / 1000).ceil();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final locked = ref.watch(pinLockProvider).isLocked;
    return AuthPage(
      title: 'Change PIN',
      subtitle: 'First, type your current 6-digit PIN.',
      onBack: () => context.pop(),
      children: [
        PinField(
          key: const Key('current-pin-field'),
          label: 'Current PIN',
          length: _pin.length,
          active: true,
          hasError: _error != null,
          status: _waiting ? 'Try again in ${_clock(_waitLeft)}' : null,
        ),
        const SizedBox(height: 18),
        PinKeypad(
          keySize: 66,
          enabled: !_waiting && !locked && !_busy,
          onDigit: _digit,
          onDelete: () => setState(() {
            if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
          }),
          onClear: () => setState(() => _pin = ''),
        ),
        const SizedBox(height: 18),
        if (_error != null) FormMessage(_error!),
      ],
    );
  }
}
