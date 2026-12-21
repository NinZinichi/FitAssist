import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/domain/pin_lock.dart';

/// Locks the Web Admin after 2 minutes without activity (no mouse, touch or
/// keyboard on the page), SPEC section 2.
class AdminIdleLock extends StatefulWidget {
  const AdminIdleLock({
    super.key,
    required this.auth,
    required this.pin,
    required this.child,
    this.now = DateTime.now,
  });

  final AuthRepository auth;
  final PinLock pin;
  final Widget child;
  final DateTime Function() now;

  /// Allen, 2026-12-21. (The phone's 5 minutes in the background stay.)
  static const limit = Duration(minutes: 2);

  static const checkEvery = Duration(seconds: 5);

  @override
  State<AdminIdleLock> createState() => _AdminIdleLockState();
}

class _AdminIdleLockState extends State<AdminIdleLock> {
  late DateTime _lastActivity = widget.now();
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
    _timer = Timer.periodic(AdminIdleLock.checkEvery, (_) => _check());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    _timer.cancel();
    super.dispose();
  }

  bool _key(KeyEvent _) {
    _active();
    return false; // The key still goes to the page.
  }

  void _active() {
    // Check first: after the computer slept, the timer may not have run yet
    // and the first mouse move must not count as "still here".
    _check();
    _lastActivity = widget.now();
  }

  void _check() {
    final idle = widget.now().difference(_lastActivity);
    // A clock set back gives a negative time; that locks too.
    if (idle < AdminIdleLock.limit && !idle.isNegative) return;
    _lastActivity = widget.now();
    final auth = widget.auth;
    if (!auth.isSignedIn) return;
    if (auth.isResettingPassword) {
      auth.cancelReset();
    } else if (!widget.pin.hasPin) {
      // Left while choosing the first PIN: the password is needed again,
      // or anyone could choose it.
      auth.signOut();
    } else {
      widget.pin.lockNow();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _active(),
      onPointerMove: (_) => _active(),
      onPointerHover: (_) => _active(),
      onPointerSignal: (_) => _active(),
      child: widget.child,
    );
  }
}
