import 'package:flutter/foundation.dart';

import 'auth_repository.dart';
import 'pin_hasher.dart';
import 'pin_rules.dart';

/// Where the PIN details are kept on the phone (the real one is the
/// phone's locked storage; tests use a pretend one).
abstract class PinStore {
  Future<Map<String, String>> readAll();
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// One reading of the phone's "time since it was turned on" counter.
/// The user cannot change it (unlike the clock), so waits use it.
class ClockReading {
  const ClockReading({required this.sinceBoot, required this.bootCount});

  /// Time since the phone was turned on.
  final Duration sinceBoot;

  /// How many times the phone has been turned on. A new number means the
  /// phone was restarted, so [sinceBoot] started again from zero.
  final int bootCount;
}

abstract class DeviceClock {
  Future<ClockReading> read();
}

/// What happened after entering a PIN.
sealed class PinResult {
  const PinResult();
}

class PinRight extends PinResult {
  const PinRight();
}

/// Wrong PIN, no wait yet.
class PinWrong extends PinResult {
  const PinWrong();
}

/// Wait this long before trying again.
class PinWait extends PinResult {
  const PinWait(this.left);
  final Duration left;
}

/// Locked: only the email code unlocks it.
class PinLocked extends PinResult {
  const PinLocked();
}

/// Keeps the PIN for this phone and decides when it must be asked
/// (SPEC section 2).
///
/// Everything saved is read once at the start ([load]), so the screen map
/// can ask questions at once without waiting.
class PinLock extends ChangeNotifier {
  PinLock({
    required this._store,
    required this._clock,
    required this._auth,
    this._hasher = const PinHasher(),
  }) {
    _auth.addListener(_authChanged);
    _userId = _auth.currentUserId;
  }

  final PinStore _store;
  final DeviceClock _clock;
  final AuthRepository _auth;
  final PinHasher _hasher;

  // Names of the saved values.
  static const kOwner = 'pin_owner';
  static const kSalt = 'pin_salt';
  static const kHash = 'pin_hash';
  static const kWrong = 'pin_wrong_count';
  static const kLocked = 'pin_locked';
  static const kWaitEnd = 'pin_wait_end_ms';
  static const kWaitBoot = 'pin_wait_boot';
  static const kWaitLength = 'pin_wait_length_ms';

  Map<String, String> _saved = {};

  /// The signed-in account, as last seen.
  String? _userId;

  /// The account that typed the right PIN since the app opened or since
  /// it last signed in. Null = PIN not entered yet.
  String? _unlockedFor;

  /// True between a right email code and saving the new PIN.
  bool _resetCodeOk = false;

  /// "Time since turned on" when the app went to the background.
  Duration? _leftAt;

  /// Reads the saved PIN details. Call once when the app starts.
  Future<void> load() async {
    _saved = Map.of(await _store.readAll());
  }

  // ---------------------------------------------------------------- state

  /// True when this phone has a PIN for the signed-in account.
  bool get hasPin {
    final id = _auth.currentUserId;
    return id != null && _saved[kOwner] == id && _saved[kHash] != null;
  }

  /// True when the PIN must be entered before anything else.
  bool get needsPin => hasPin && _unlockedFor != _auth.currentUserId;

  /// True after the 8th wrong PIN (until a new PIN is set).
  bool get isLocked => hasPin && _saved[kLocked] == 'true';

  /// Wrong PINs in a row so far.
  int get wrongCount => int.tryParse(_saved[kWrong] ?? '') ?? 0;

  /// True between a right email code and saving the new PIN.
  bool get isResetting => _resetCodeOk && hasPin;

  // -------------------------------------------------------------- actions

  /// Saves a new PIN for the signed-in account (first PIN, a changed PIN,
  /// or a new PIN after the email code). Clears wrong tries, waits and the
  /// lock, and counts as entered.
  Future<void> setPin(String pin) async {
    final id = _auth.currentUserId;
    if (id == null) throw StateError('Not signed in');
    if (!PinRules.isValid(pin)) throw ArgumentError('PIN must be 6 digits');
    final salt = _hasher.newSalt();
    await _clearSaved();
    await _save(kOwner, id);
    await _save(kSalt, salt);
    await _save(kHash, _hasher.hash(pin, salt));
    _unlockedFor = id;
    _resetCodeOk = false;
    notifyListeners();
  }

  /// Removes the PIN from this phone (the account was deleted).
  Future<void> forget() async {
    _unlockedFor = null;
    _resetCodeOk = false;
    await _clearSaved();
    notifyListeners();
  }

  /// Checks a typed PIN and applies the wrong-PIN rule.
  Future<PinResult> enter(String pin) async {
    if (!hasPin) return const PinRight();
    if (isLocked) return const PinLocked();
    final left = await waitLeft();
    if (left > Duration.zero) return PinWait(left);

    if (_hasher.matches(pin, _saved[kSalt]!, _saved[kHash]!)) {
      await _delete(kWrong);
      await _clearWait();
      _unlockedFor = _auth.currentUserId;
      notifyListeners();
      return const PinRight();
    }

    final count = wrongCount + 1;
    await _save(kWrong, '$count');
    if (PinRules.locksAfter(count)) {
      await _clearWait();
      await _save(kLocked, 'true');
      notifyListeners();
      return const PinLocked();
    }
    final wait = PinRules.waitAfter(count);
    if (wait != null) {
      final now = await _clock.read();
      await _save(kWaitLength, '${wait.inMilliseconds}');
      await _save(kWaitEnd, '${(now.sinceBoot + wait).inMilliseconds}');
      await _save(kWaitBoot, '${now.bootCount}');
      notifyListeners();
      return PinWait(wait);
    }
    return const PinWrong();
  }

  /// How long the current wait still lasts (zero = no wait).
  /// After a phone restart the wait starts over (SPEC section 2).
  Future<Duration> waitLeft() async {
    final length = int.tryParse(_saved[kWaitLength] ?? '');
    final end = int.tryParse(_saved[kWaitEnd] ?? '');
    final boot = int.tryParse(_saved[kWaitBoot] ?? '');
    if (length == null || end == null || boot == null) return Duration.zero;

    final now = await _clock.read();
    if (now.bootCount != boot) {
      // Restarted: the counter began again at zero, so start the wait over.
      await _save(kWaitEnd, '${now.sinceBoot.inMilliseconds + length}');
      await _save(kWaitBoot, '${now.bootCount}');
      return Duration(milliseconds: length);
    }
    final leftMs = end - now.sinceBoot.inMilliseconds;
    if (leftMs <= 0) {
      await _clearWait();
      return Duration.zero;
    }
    // Never longer than the wait itself.
    return Duration(milliseconds: leftMs > length ? length : leftMs);
  }

  /// The email code was right: next, the user sets a new PIN.
  void resetCodeAccepted() {
    _resetCodeOk = true;
    notifyListeners();
  }

  /// Leaves "set a new PIN" without saving (back to Enter PIN).
  void cancelReset() {
    _resetCodeOk = false;
    notifyListeners();
  }

  /// The app went to the background.
  Future<void> appLeft() async {
    try {
      _leftAt = (await _clock.read()).sinceBoot;
    } catch (_) {
      _leftAt = null;
    }
  }

  /// The app came back: after 5+ minutes away, ask for the PIN again.
  Future<void> appBack() async {
    final leftAt = _leftAt;
    _leftAt = null;
    if (leftAt == null || !hasPin || needsPin) return;
    final now = (await _clock.read()).sinceBoot;
    // A smaller number means the phone restarted, which also counts.
    if (now < leftAt || now - leftAt >= PinRules.awayLimit) {
      _unlockedFor = null;
      notifyListeners();
    }
  }

  /// Asks for the PIN again now (Web Admin: 2 minutes without activity).
  /// Also leaves an unfinished Forgot PIN, so nobody else can finish it.
  void lockNow() {
    if (!hasPin || (needsPin && !_resetCodeOk)) return;
    _unlockedFor = null;
    _resetCodeOk = false;
    notifyListeners();
  }

  // -------------------------------------------------------------- helpers

  void _authChanged() {
    final id = _auth.currentUserId;
    if (id == _userId) return;
    _userId = id;
    // Signed out, or a new sign-in: the PIN must be entered again.
    _unlockedFor = null;
    _resetCodeOk = false;
    final owner = _saved[kOwner];
    if (id != null && owner != null && owner != id) {
      // A different account on this phone: remove the old PIN.
      _clearSaved();
    }
  }

  Future<void> _save(String key, String value) async {
    _saved[key] = value;
    await _store.write(key, value);
  }

  Future<void> _delete(String key) async {
    _saved.remove(key);
    await _store.delete(key);
  }

  Future<void> _clearWait() async {
    await _delete(kWaitEnd);
    await _delete(kWaitBoot);
    await _delete(kWaitLength);
  }

  static const _allKeys = [
    kOwner,
    kSalt,
    kHash,
    kWrong,
    kLocked,
    kWaitEnd,
    kWaitBoot,
    kWaitLength,
  ];

  /// Forgets everything at once in memory, then on the phone.
  Future<void> _clearSaved() async {
    _allKeys.forEach(_saved.remove);
    for (final k in _allKeys) {
      await _store.delete(k);
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_authChanged);
    super.dispose();
  }
}
