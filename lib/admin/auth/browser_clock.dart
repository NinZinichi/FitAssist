import '../../features/auth/domain/pin_lock.dart';

/// The wrong-PIN waits in a browser use the computer's clock: a browser has
/// no "time since turned on" counter. Changing the clock can skip a wait,
/// but the 8th wrong PIN still locks it (accepted by Allen, 2026-12-21).
class BrowserClock implements DeviceClock {
  const BrowserClock();

  @override
  Future<ClockReading> read() async => ClockReading(
    sinceBoot: Duration(milliseconds: DateTime.now().millisecondsSinceEpoch),
    bootCount: 0,
  );
}
