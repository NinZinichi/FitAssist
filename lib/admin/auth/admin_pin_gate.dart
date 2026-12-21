import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/widgets/gradient_button.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/domain/pin_lock.dart';
import '../../features/auth/domain/pin_rules.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/auth/presentation/widgets/code_input.dart';
import 'admin_card.dart';
import 'admin_code_form.dart';

/// Stands in front of every admin page (SPEC section 2):
/// no PIN in this browser yet -> choose one (cannot be skipped);
/// PIN not entered -> Enter PIN, or Forgot PIN.
///
/// When it locks in the middle of work, the page stays underneath, hidden,
/// so half-typed text is still there after the right PIN. Before the first
/// unlock the page is not built at all.
class AdminPinGate extends StatefulWidget {
  const AdminPinGate({
    super.key,
    required this.auth,
    required this.pin,
    required this.child,
  });

  final AuthRepository auth;
  final PinLock pin;
  final Widget child;

  @override
  State<AdminPinGate> createState() => _AdminPinGateState();
}

class _AdminPinGateState extends State<AdminPinGate> {
  late final _changes = Listenable.merge([widget.auth, widget.pin]);

  /// The account whose pages are open (kept while locked).
  String? _openFor;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) {
        final auth = widget.auth;
        final pin = widget.pin;
        final id = auth.currentUserId;
        final guarded = auth.isSignedIn && !auth.isResettingPassword;
        final closed = guarded && (!pin.hasPin || pin.needsPin);
        if (!guarded) {
          _openFor = null;
        } else if (!closed) {
          _openFor = id;
        }
        final showPage = !closed || _openFor == id;

        return Stack(
          fit: StackFit.expand,
          children: [
            if (showPage)
              Offstage(
                key: const ValueKey('admin-page'),
                offstage: closed,
                child: TickerMode(
                  enabled: !closed,
                  child: ExcludeFocus(excluding: closed, child: widget.child),
                ),
              ),
            if (closed)
              Overlay.wrap(
                key: const ValueKey('admin-pin'),
                child: FocusScope(autofocus: true, child: _screen(auth, pin)),
              ),
          ],
        );
      },
    );
  }

  Widget _screen(AuthRepository auth, PinLock pin) {
    if (!pin.hasPin || pin.isResetting) {
      return AdminSetPin(
        key: ValueKey(pin.isResetting),
        auth: auth,
        pin: pin,
        isReset: pin.isResetting,
      );
    }
    return AdminEnterPin(auth: auth, pin: pin);
  }
}

/// Choose a PIN: 6 digits, then the same 6 again.
class AdminSetPin extends StatefulWidget {
  const AdminSetPin({
    super.key,
    required this.auth,
    required this.pin,
    required this.isReset,
  });

  final AuthRepository auth;
  final PinLock pin;

  /// After a Forgot PIN email code.
  final bool isReset;

  @override
  State<AdminSetPin> createState() => _AdminSetPinState();
}

class _AdminSetPinState extends State<AdminSetPin> {
  final _digits = TextEditingController();

  /// The first PIN typed; null while typing it.
  String? _first;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _digits.dispose();
    super.dispose();
  }

  Future<void> _completed(String pin) async {
    if (_busy) return;
    if (_first == null) {
      setState(() {
        _first = pin;
        _error = null;
        _digits.clear();
      });
      return;
    }
    if (pin != _first) {
      setState(() {
        _error = "The PINs don't match. Type it again.";
        _digits.clear();
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Saving shows the page by itself.
      await widget.pin.setPin(pin);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not save the PIN. Please try again.';
        _digits.clear();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startOver() => setState(() {
    _first = null;
    _error = null;
    _digits.clear();
  });

  @override
  Widget build(BuildContext context) {
    final again = _first != null;
    return AdminCard(
      title: widget.isReset ? 'Set a New PIN' : 'Create Your PIN',
      subtitle: again
          ? 'Type the same 6 digits again.'
          : 'Type 6 digits on your keyboard. This browser will ask for this '
                'PIN when you open the Web Admin or after 2 minutes without '
                'activity.',
      children: [
        CodeInput(
          controller: _digits,
          obscure: true,
          hasError: _error != null,
          onCompleted: _completed,
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[
          FormMessage(_error!),
          const SizedBox(height: 10),
        ],
        if (again)
          AdminLink(
            label: 'Choose a different PIN',
            onPressed: _busy ? null : _startOver,
          ),
        if (widget.isReset)
          AdminLink(
            label: 'Back',
            onPressed: _busy ? null : widget.pin.cancelReset,
          )
        else
          AdminLink(
            label: 'Log Out',
            onPressed: _busy ? null : widget.auth.signOut,
          ),
      ],
    );
  }
}

/// Enter the PIN with the keyboard; it is checked after the 6th digit.
/// No Log Out here, same as the phone (SPEC section 2).
class AdminEnterPin extends StatefulWidget {
  const AdminEnterPin({super.key, required this.auth, required this.pin});

  final AuthRepository auth;
  final PinLock pin;

  @override
  State<AdminEnterPin> createState() => _AdminEnterPinState();
}

class _AdminEnterPinState extends State<AdminEnterPin> {
  final _digits = TextEditingController();
  bool _busy = false;
  bool _sending = false;
  bool _codeSent = false;
  String? _error;

  /// Time left in a wrong-PIN wait; zero = no wait.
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
    _digits.dispose();
    super.dispose();
  }

  Future<void> _checkWait() async {
    final left = await widget.pin.waitLeft();
    if (mounted) _startWait(left);
  }

  void _startWait(Duration left) {
    _timer?.cancel();
    setState(() => _waitLeft = left);
    if (left <= Duration.zero) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final now = await widget.pin.waitLeft();
      if (!mounted) return;
      setState(() => _waitLeft = now);
      if (now <= Duration.zero) _timer?.cancel();
    });
  }

  bool get _waiting => _waitLeft > Duration.zero;

  Future<void> _submit(String typed) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final pin = widget.pin;
    // Another tab may have changed the PIN or used up tries, so read the
    // browser's notes again before every try.
    try {
      await pin.load();
    } catch (_) {
      // Unreadable: the notes already in memory are used.
    }
    if (!pin.hasPin) {
      // Removed from the browser: the password is needed again.
      await widget.auth.signOut();
      return;
    }
    final result = await pin.enter(typed);
    if (!mounted) return; // Right: the page is shown.
    setState(() {
      _busy = false;
      _digits.clear();
      _error = result is PinWrong ? 'Wrong PIN. Try again.' : null;
    });
    if (result is PinWait) _startWait(result.left);
  }

  /// Forgot PIN (or locked): email a code to the signed-in account.
  Future<void> _sendCode() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.auth.sendPinCode();
      if (mounted) setState(() => _codeSent = true);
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
    final pin = widget.pin;
    final email = widget.auth.currentEmail ?? '';

    if (_codeSent) {
      return AdminCodeForm(
        title: 'Enter PIN Reset Code',
        subtitle:
            'We sent a 6-digit code to $email. '
            'It can take a minute; check Spam too.',
        onCode: (code) async {
          await widget.auth.verifyPinCode(code);
          pin.resetCodeAccepted();
        },
        onResend: widget.auth.sendPinCode,
        onBack: () => setState(() => _codeSent = false),
      );
    }

    if (pin.isLocked) {
      return AdminCard(
        title: 'PIN Locked',
        children: [
          FormMessage(
            'Your PIN is locked after too many wrong tries. We will email a '
            '6-digit code to $email so you can set a new PIN.',
          ),
          const SizedBox(height: 18),
          if (_error != null) ...[
            FormMessage(_error!),
            const SizedBox(height: 14),
          ],
          GradientButton(
            label: 'Email Me a Code',
            busy: _sending,
            onPressed: _sendCode,
          ),
        ],
      );
    }

    // After the 7th wrong PIN: one last try.
    final lastTry = pin.wrongCount == PinRules.lockAt - 1;
    final String? message;
    if (_waiting) {
      message =
          'Too many wrong tries. Try again in ${_clock(_waitLeft)}.'
          '${lastTry ? ' The next wrong PIN locks it.' : ''}';
    } else {
      message =
          _error ?? (lastTry ? 'Last try: one more wrong PIN locks it.' : null);
    }

    return AdminCard(
      title: 'Enter Your PIN',
      subtitle: 'Type your 6-digit PIN on your keyboard.\n$email',
      children: [
        CodeInput(
          controller: _digits,
          obscure: true,
          enabled: !_waiting,
          hasError: _error != null,
          onCompleted: _submit,
        ),
        const SizedBox(height: 16),
        if (message != null) ...[
          FormMessage(message),
          const SizedBox(height: 10),
        ],
        AdminLink(label: 'Forgot PIN?', onPressed: _sending ? null : _sendCode),
      ],
    );
  }
}
