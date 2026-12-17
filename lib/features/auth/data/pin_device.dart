import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/pin_lock.dart';

/// The PIN details in the phone's locked storage (flutter_secure_storage:
/// encrypted with a key the phone keeps locked away).
class SecurePinStore implements PinStore {
  SecurePinStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<Map<String, String>> readAll() async {
    final all = await _storage.readAll();
    return {
      for (final e in all.entries)
        if (e.key.startsWith('pin_')) e.key: e.value,
    };
  }

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Android's "time since turned on" counter and restart count
/// (MainActivity.kt answers on this channel).
class AndroidDeviceClock implements DeviceClock {
  static const _channel = MethodChannel('fitassist/device_clock');

  @override
  Future<ClockReading> read() async {
    final r = await _channel.invokeMapMethod<String, int>('read');
    return ClockReading(
      sinceBoot: Duration(milliseconds: r!['sinceBootMs']!),
      bootCount: r['bootCount']!,
    );
  }
}
