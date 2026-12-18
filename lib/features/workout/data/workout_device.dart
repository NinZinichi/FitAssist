import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../domain/workout_repository.dart';

/// The phone's notification sound and keeping the screen on.
class PhoneWorkoutDevice implements WorkoutDevice {
  /// Played by MainActivity.kt (Android's default notification sound, as a
  /// notification: quiet when the phone is on silent).
  static const _sound = MethodChannel('fitassist/sound');

  @override
  Future<void> ring() => _sound.invokeMethod<bool>('ring');

  @override
  Future<void> keepAwake(bool on) => WakelockPlus.toggle(enable: on);
}

/// The workout in progress, in the phone's locked storage (one per account).
class SecureWorkoutSessionStore implements WorkoutSessionStore {
  SecureWorkoutSessionStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _key(String userId) => 'workout_session_$userId';

  @override
  Future<String?> read(String userId) => _storage.read(key: _key(userId));

  @override
  Future<void> write(String userId, String json) =>
      _storage.write(key: _key(userId), value: json);

  @override
  Future<void> clear(String userId) => _storage.delete(key: _key(userId));
}
