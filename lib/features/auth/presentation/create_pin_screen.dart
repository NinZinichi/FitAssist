import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../data/auth_providers.dart';
import '../domain/pin_rules.dart';
import 'widgets/auth_page.dart';
import 'widgets/pin_keypad.dart';

/// Create the 6-digit PIN, typed twice (mockup 07B).
/// [isReset]: after a Forgot PIN email code ("Set a New PIN").
/// [isChange]: Profile & Settings → Change PIN, after the current PIN.
/// When done it goes back to the screen it came from (Home or Security &
/// PIN); after a reset it goes to Home.
class CreatePinScreen extends ConsumerStatefulWidget {
  const CreatePinScreen({
    super.key,
    this.isReset = false,
    this.isChange = false,
  });

  final bool isReset;
  final bool isChange;

  @override
  ConsumerState<CreatePinScreen> createState() => _CreatePinScreenState();
}

class _CreatePinScreenState extends ConsumerState<CreatePinScreen> {
  String _pin = '';
  String _confirm = '';

  /// Which box the keys type into.
  bool _typingConfirm = false;
  bool _busy = false;
  String? _error;

  bool get _matches => _confirm.length == PinRules.length && _confirm == _pin;

  void _digit(String d) {
    setState(() {
      _error = null;
      if (!_typingConfirm && _pin.length < PinRules.length) {
        _pin += d;
        if (_pin.length == PinRules.length) _typingConfirm = true;
      } else if (_confirm.length < PinRules.length) {
        _typingConfirm = true;
        _confirm += d;
      }
    });
  }

  void _delete() {
    setState(() {
      _error = null;
      if (_typingConfirm && _confirm.isNotEmpty) {
        _confirm = _confirm.substring(0, _confirm.length - 1);
      } else {
        _typingConfirm = false;
        if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
      }
    });
  }

  void _clear() => setState(() {
    _pin = '';
    _confirm = '';
    _typingConfirm = false;
    _error = null;
  });

  Future<void> _submit() async {
    if (_pin.length < PinRules.length) {
      setState(() => _error = 'Enter a 6-digit PIN.');
      return;
    }
    if (_confirm.length < PinRules.length) {
      setState(() => _error = 'Type the same PIN again to confirm it.');
      return;
    }
    if (!_matches) {
      setState(() {
        _error = "The PINs don't match. Try again.";
        _confirm = '';
        _typingConfirm = true;
      });
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(pinLockProvider).setPin(_pin);
      // Let the screen map finish reacting to the new PIN before leaving,
      // or it can put this screen back.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.isChange ? 'PIN changed.' : 'PIN saved.'),
        ),
      );
      if (!widget.isReset && context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.home);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save the PIN. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _back() {
    if (widget.isReset) {
      ref.read(pinLockProvider).cancelReset();
    } else {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? confirmStatus;
    final Color? confirmColor;
    if (_confirm.length < PinRules.length) {
      confirmStatus = 'Retype PIN';
      confirmColor = null;
    } else if (_matches) {
      confirmStatus = 'PINs match';
      confirmColor = AppColors.success;
    } else {
      confirmStatus = "PINs don't match";
      confirmColor = AppColors.error;
    }

    return PopScope(
      canPop: !widget.isReset,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AuthPage(
        title: widget.isReset
            ? 'Set a New PIN'
            : widget.isChange
            ? 'Choose a New PIN'
            : 'Create Account PIN',
        subtitle: widget.isReset || widget.isChange
            ? 'Choose a new 6-digit PIN for this phone.'
            : 'Set a 6-digit PIN to secure your FitAssist account.',
        onBack: _back,
        children: [
          PinField(
            key: const Key('pin-field'),
            label: 'Enter 6-Digit PIN',
            length: _pin.length,
            active: !_typingConfirm,
            onTap: () => setState(() => _typingConfirm = false),
          ),
          const SizedBox(height: 14),
          PinField(
            key: const Key('confirm-pin-field'),
            label: 'Confirm 6-Digit PIN',
            length: _confirm.length,
            active: _typingConfirm,
            hasError: _confirm.length == PinRules.length && !_matches,
            status: confirmStatus,
            statusColor: confirmColor,
            onTap: () => setState(() => _typingConfirm = true),
          ),
          const SizedBox(height: 18),
          PinKeypad(
            keySize: 66,
            onDigit: _digit,
            onDelete: _delete,
            onClear: _clear,
          ),
          const SizedBox(height: 18),
          if (_error != null) ...[
            FormMessage(_error!),
            const SizedBox(height: 14),
          ],
          GradientButton(label: 'Confirm PIN', busy: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}
