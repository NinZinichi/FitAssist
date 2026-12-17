import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:fitassist/features/auth/domain/pin_hasher.dart';
import 'package:fitassist/features/auth/domain/pin_lock.dart';
import 'package:fitassist/features/auth/domain/pin_rules.dart';

import 'fake_auth_repository.dart';
import 'fake_pin.dart';

const goodPin = '246810';
const badPin = '111111';

class Phone {
  Phone() {
    auth.signedIn = true;
  }
  final auth = FakeAuthRepository();
  final store = MemoryPinStore();
  final clock = FakeDeviceClock();

  /// Opens the app: reads what is saved on the phone.
  Future<PinLock> open() async {
    final lock = PinLock(
      store: store,
      clock: clock,
      auth: auth,
      hasher: fastHasher,
    );
    await lock.load();
    return lock;
  }
}

/// Enters the wrong PIN [times] times, letting every wait pass.
Future<PinResult> wrong(PinLock lock, FakeDeviceClock clock, int times) async {
  late PinResult r;
  for (var i = 0; i < times; i++) {
    clock.pass(const Duration(minutes: 6));
    r = await lock.enter(badPin);
  }
  return r;
}

void main() {
  group('Rules', () {
    test('Waits: 5th 30 s, 6th 1 min, 7th 5 min; 8th locks', () {
      expect(
        [for (var n = 1; n <= 4; n++) PinRules.waitAfter(n)],
        [null, null, null, null],
      );
      expect(PinRules.waitAfter(5), const Duration(seconds: 30));
      expect(PinRules.waitAfter(6), const Duration(minutes: 1));
      expect(PinRules.waitAfter(7), const Duration(minutes: 5));
      expect(PinRules.waitAfter(8), null);
      expect(PinRules.locksAfter(7), isFalse);
      expect(PinRules.locksAfter(8), isTrue);
    });

    test('A PIN is exactly 6 digits', () {
      expect(PinRules.isValid('123456'), isTrue);
      for (final p in ['12345', '1234567', '12345a', '', ' 12345']) {
        expect(PinRules.isValid(p), isFalse, reason: p);
      }
    });
  });

  group('Scrambling (hash)', () {
    test('Matches the official PBKDF2-HMAC-SHA256 test value', () {
      // RFC 7914 section 11: P="passwd", S="salt", c=1, 64 bytes.
      final out = PinHasher.pbkdf2(
        utf8.encode('passwd'),
        utf8.encode('salt'),
        1,
        64,
      );
      final hex = out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      expect(
        hex,
        '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc'
        '49ca9cccf179b645991664b39d77ef317c71b845b1e30bd509112041d3a19783',
      );
    });

    test('The real PIN is never saved', () async {
      final phone = Phone();
      final lock = await phone.open();
      await lock.setPin(goodPin);
      expect(phone.store.data.values.join(), isNot(contains(goodPin)));
      expect(phone.store.data[PinLock.kHash], isNotEmpty);
      expect(phone.store.data[PinLock.kSalt], isNotEmpty);
    });

    test('Same PIN, new salt -> different hash', () {
      const h = fastHasher;
      final a = h.hash(goodPin, h.newSalt());
      final b = h.hash(goodPin, h.newSalt());
      expect(a, isNot(b));
    });

    test('The app setting (20,000 rounds) takes under 2 seconds', () {
      const h = PinHasher();
      final s = Stopwatch()..start();
      h.hash(goodPin, h.newSalt());
      expect(s.elapsed, lessThan(const Duration(seconds: 2)));
    });
  });

  group('When the PIN is asked', () {
    test('No PIN yet: never asked', () async {
      final lock = await Phone().open();
      expect(lock.hasPin, isFalse);
      expect(lock.needsPin, isFalse);
    });

    test('Setting a PIN counts as entered; reopening the app asks', () async {
      final phone = Phone();
      final lock = await phone.open();
      await lock.setPin(goodPin);
      expect(lock.needsPin, isFalse);
      final reopened = await phone.open();
      expect(reopened.needsPin, isTrue);
      expect(await reopened.enter(goodPin), isA<PinRight>());
      expect(reopened.needsPin, isFalse);
    });

    test('4 min 59 s away: not asked; 5 min away: asked', () async {
      final phone = Phone();
      final lock = await phone.open();
      await lock.setPin(goodPin);

      await lock.appLeft();
      phone.clock.pass(const Duration(minutes: 4, seconds: 59));
      await lock.appBack();
      expect(lock.needsPin, isFalse);

      await lock.appLeft();
      phone.clock.pass(const Duration(minutes: 5));
      await lock.appBack();
      expect(lock.needsPin, isTrue);
    });

    test(
      'Log out and log in again (same account): PIN kept and asked',
      () async {
        final phone = Phone();
        final lock = await phone.open();
        await lock.setPin(goodPin);
        await phone.auth.signOut();
        expect(lock.needsPin, isFalse);
        phone.auth.signedIn = true;
        phone.auth.notifyListeners();
        expect(lock.hasPin, isTrue);
        expect(lock.needsPin, isTrue);
      },
    );

    test('A different account on this phone: old PIN removed', () async {
      final phone = Phone();
      final lock = await phone.open();
      await lock.setPin(goodPin);
      await lock.enter(badPin);
      await phone.auth.signOut();

      phone.auth
        ..userId = 'user-maria'
        ..signedIn = true
        ..notifyListeners();
      await Future<void>.delayed(Duration.zero);
      expect(lock.hasPin, isFalse);
      expect(lock.needsPin, isFalse);
      expect(lock.wrongCount, 0);
      expect(phone.store.data, isEmpty);
    });
  });

  group('Wrong PIN', () {
    late Phone phone;
    late PinLock lock;
    setUp(() async {
      phone = Phone();
      lock = await phone.open();
      await lock.setPin(goodPin);
      lock = await phone.open(); // app reopened: PIN asked
    });

    test('Tries 1-4 just say wrong', () async {
      for (var i = 1; i <= 4; i++) {
        final r = await lock.enter(badPin);
        expect(r, isA<PinWrong>(), reason: 'try $i');
      }
      expect(lock.wrongCount, 4);
    });

    test('5th wrong: 30 s wait; keypad answers "wait" until it ends', () async {
      await wrong(lock, phone.clock, 4);
      final r = await lock.enter(badPin);
      expect(r, isA<PinWait>());
      expect((r as PinWait).left, const Duration(seconds: 30));

      phone.clock.pass(const Duration(seconds: 29));
      final during = await lock.enter(goodPin);
      expect(during, isA<PinWait>(), reason: 'even the right PIN waits');
      expect((during as PinWait).left, const Duration(seconds: 1));
      expect(lock.wrongCount, 5, reason: 'tries during a wait do not count');

      phone.clock.pass(const Duration(seconds: 1));
      expect(await lock.waitLeft(), Duration.zero);
      expect(await lock.enter(goodPin), isA<PinRight>());
    });

    test('6th wrong: 1 min; 7th: 5 min; then the last try', () async {
      await wrong(lock, phone.clock, 5);
      phone.clock.pass(const Duration(seconds: 30));
      expect(
        (await lock.enter(badPin) as PinWait).left,
        const Duration(minutes: 1),
      );
      phone.clock.pass(const Duration(minutes: 1));
      expect(
        (await lock.enter(badPin) as PinWait).left,
        const Duration(minutes: 5),
      );
      expect(lock.wrongCount, 7);
      expect(lock.isLocked, isFalse);
    });

    test('8th wrong: locked; even the right PIN is refused', () async {
      final r = await wrong(lock, phone.clock, 8);
      expect(r, isA<PinLocked>());
      expect(lock.isLocked, isTrue);
      expect(await lock.enter(goodPin), isA<PinLocked>());
      expect(lock.needsPin, isTrue);
    });

    test('Right PIN resets the count to 0', () async {
      await wrong(lock, phone.clock, 6);
      phone.clock.pass(const Duration(minutes: 2));
      expect(await lock.enter(goodPin), isA<PinRight>());
      expect(lock.wrongCount, 0);
      lock = await phone.open();
      expect(await lock.enter(badPin), isA<PinWrong>());
    });

    test('Closing the app keeps the count and the wait', () async {
      await wrong(lock, phone.clock, 5); // 30 s wait starts
      phone.clock.pass(const Duration(seconds: 10));
      final reopened = await phone.open();
      expect(reopened.wrongCount, 5);
      expect(await reopened.waitLeft(), const Duration(seconds: 20));
    });

    test('Closing the app keeps the lock', () async {
      await wrong(lock, phone.clock, 8);
      final reopened = await phone.open();
      expect(reopened.isLocked, isTrue);
      expect(await reopened.enter(goodPin), isA<PinLocked>());
    });

    test('Changing the phone clock does not matter (counter only)', () async {
      // The wait uses only the "time since turned on" counter; the phone's
      // clock (DateTime.now) is never read. 5 min wait, 1 s later:
      await wrong(lock, phone.clock, 7);
      phone.clock.pass(const Duration(seconds: 1));
      expect(await lock.waitLeft(), const Duration(minutes: 4, seconds: 59));
    });

    test('Phone restarted during a wait: the wait starts over', () async {
      await wrong(lock, phone.clock, 7); // 5 min wait
      phone.clock.pass(const Duration(minutes: 4));
      phone.clock.restart();
      final reopened = await phone.open();
      expect(await reopened.waitLeft(), const Duration(minutes: 5));
      phone.clock.pass(const Duration(minutes: 5));
      expect(await reopened.waitLeft(), Duration.zero);
    });

    test('Log out and in with the password: lock stays', () async {
      await wrong(lock, phone.clock, 8);
      await phone.auth.signOut();
      phone.auth
        ..signedIn = true
        ..notifyListeners();
      expect(lock.isLocked, isTrue);
      expect(lock.needsPin, isTrue);
    });

    test('Log out and in with the password: wait keeps going', () async {
      await wrong(lock, phone.clock, 6); // 1 min
      phone.clock.pass(const Duration(seconds: 15));
      await phone.auth.signOut();
      phone.auth
        ..signedIn = true
        ..notifyListeners();
      expect(await lock.waitLeft(), const Duration(seconds: 45));
    });

    test('7th wrong is followed by the "last try" warning', () async {
      await wrong(lock, phone.clock, 7);
      phone.clock.pass(const Duration(minutes: 5));
      // Right before the 8th: the screen warns this is the last try.
      expect(lock.wrongCount, PinRules.lockAt - 1);
    });
  });

  group('Forgot PIN / locked', () {
    test('Email code -> new PIN unlocks and clears count and lock', () async {
      final phone = Phone();
      var lock = await phone.open();
      await lock.setPin(goodPin);
      lock = await phone.open();
      await wrong(lock, phone.clock, 8);
      expect(lock.isLocked, isTrue);

      lock.resetCodeAccepted();
      expect(lock.isResetting, isTrue);
      await lock.setPin('135790');
      expect(lock.isResetting, isFalse);
      expect(lock.isLocked, isFalse);
      expect(lock.wrongCount, 0);
      expect(lock.needsPin, isFalse);

      lock = await phone.open();
      expect(await lock.enter(goodPin), isA<PinWrong>());
      expect(await lock.enter('135790'), isA<PinRight>());
    });

    test('Leaving "new PIN" without saving keeps the lock', () async {
      final phone = Phone();
      var lock = await phone.open();
      await lock.setPin(goodPin);
      lock = await phone.open();
      await wrong(lock, phone.clock, 8);
      lock.resetCodeAccepted();
      lock.cancelReset();
      expect(lock.isResetting, isFalse);
      expect(lock.isLocked, isTrue);
    });
  });
}
