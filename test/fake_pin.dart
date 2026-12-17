import 'package:fitassist/features/auth/domain/pin_hasher.dart';
import 'package:fitassist/features/auth/domain/pin_lock.dart';

/// Pretend phone storage for tests (just a list in memory).
class MemoryPinStore implements PinStore {
  final Map<String, String> data = {};

  @override
  Future<Map<String, String>> readAll() async => Map.of(data);

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

/// Pretend "time since turned on" counter that tests move by hand.
class FakeDeviceClock implements DeviceClock {
  Duration sinceBoot = const Duration(hours: 1);
  int bootCount = 7;

  void pass(Duration d) => sinceBoot += d;

  /// Pretend the phone was restarted [after] ago.
  void restart({Duration after = const Duration(seconds: 10)}) {
    bootCount++;
    sinceBoot = after;
  }

  @override
  Future<ClockReading> read() async =>
      ClockReading(sinceBoot: sinceBoot, bootCount: bootCount);
}

/// Few rounds so tests run fast (the app uses 20,000).
const fastHasher = PinHasher(rounds: 10);
