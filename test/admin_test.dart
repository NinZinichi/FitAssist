import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/admin/admin_app.dart';
import 'package:fitassist/admin/auth/admin_pin_gate.dart';
import 'package:fitassist/features/auth/data/auth_providers.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/auth/domain/pin_lock.dart';

import 'fake_auth_repository.dart';
import 'fake_pin.dart';

/// Everything one pretend browser has.
class Browser {
  final auth = FakeAuthRepository()
    ..webAdmin = true
    ..isAdmin = true;
  final store = MemoryPinStore();
  final clock = FakeDeviceClock();
  DateTime time = DateTime(2026, 12, 21, 9);
  bool checkWorks = true;

  /// Opens (or refreshes) the page.
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    final pin = PinLock(
      store: store,
      clock: clock,
      auth: auth,
      hasher: fastHasher,
    );
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          pinLockProvider.overrideWithValue(pin),
        ],
        child: AdminStart(
          auth: auth,
          pin: pin,
          check: () async => checkWorks,
          now: () => time,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Nobody touches the page for [d].
  Future<void> idle(WidgetTester tester, Duration d) async {
    time = time.add(d);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }
}

Future<void> press(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> logIn(WidgetTester tester, {String? password}) async {
  await tester.enterText(
    find.byKey(const Key('email')),
    FakeAuthRepository.email,
  );
  await tester.enterText(
    find.byKey(const Key('password')),
    password ?? FakeAuthRepository.password,
  );
  await press(tester, 'Sign In');
}

Future<void> digits(WidgetTester tester, String d) async {
  await tester.enterText(find.byKey(const Key('code-field')), d);
  await tester.pumpAndSettle();
}

/// Login, first PIN 482915, dashboard.
Future<Browser> loggedIn(WidgetTester tester) async {
  final b = Browser();
  await b.open(tester);
  await logIn(tester);
  await digits(tester, '482915');
  await digits(tester, '482915');
  expect(find.text('Coming soon'), findsOneWidget);
  return b;
}

void main() {
  group('Admin login', () {
    testWidgets('Signed out: only the login page, no sign-up', (tester) async {
      await Browser().open(tester);
      expect(find.text('ADMINISTRATOR ACCESS'), findsOneWidget);
      expect(find.text('FitAssist Admin'), findsOneWidget);
      expect(find.textContaining('Sign Up'), findsNothing);
    });

    testWidgets('Empty form says what is missing', (tester) async {
      await Browser().open(tester);
      await press(tester, 'Sign In');
      expect(find.text('Enter your email'), findsOneWidget);
      expect(find.text('Enter your password'), findsWidgets);
    });

    testWidgets('Wrong password is refused', (tester) async {
      final b = Browser();
      await b.open(tester);
      await logIn(tester, password: 'wrongF1!');
      expect(find.text('Wrong email or password.'), findsOneWidget);
      expect(b.auth.isSignedIn, isFalse);
    });

    testWidgets('A normal user is refused and told why', (tester) async {
      final b = Browser()..auth.isAdmin = false;
      await b.open(tester);
      await logIn(tester);
      expect(find.text(AuthMessages.notAdminOnWeb), findsOneWidget);
      expect(find.text('Create Your PIN'), findsNothing);
      expect(b.auth.isSignedIn, isFalse);
    });

    testWidgets('The check cannot finish: nobody gets in, then Try Again', (
      tester,
    ) async {
      final b = Browser()
        ..auth.signedIn = true
        ..checkWorks = false;
      await b.open(tester);
      expect(find.textContaining('Could not check'), findsOneWidget);
      expect(find.text('Dashboard'), findsNothing);
      b.checkWorks = true;
      await press(tester, 'Try Again');
      // This browser has no PIN, so the password is needed.
      expect(find.text('Sign In'), findsOneWidget);
    });

    testWidgets('Forgot password: code, new password, then the PIN', (
      tester,
    ) async {
      final b = Browser();
      await b.open(tester);
      await press(tester, 'Forgot your password?');
      await tester.enterText(
        find.byKey(const Key('email')),
        FakeAuthRepository.email,
      );
      await press(tester, 'Send Code');
      await digits(tester, '000000');
      expect(find.textContaining('wrong or has expired'), findsOneWidget);
      await digits(tester, FakeAuthRepository.goodCode);
      expect(find.text('New Password'), findsWidgets);
      await tester.enterText(find.byKey(const Key('password')), 'Newpass1!');
      await tester.enterText(
        find.byKey(const Key('confirm-password')),
        'Newpass1!',
      );
      await press(tester, 'Save Password');
      expect(b.auth.newPassword, 'Newpass1!');
      expect(find.text('Create Your PIN'), findsOneWidget);
    });

    testWidgets('Forgot password does not let a normal user in', (
      tester,
    ) async {
      final b = Browser()..auth.isAdmin = false;
      await b.open(tester);
      await press(tester, 'Forgot your password?');
      await tester.enterText(
        find.byKey(const Key('email')),
        FakeAuthRepository.email,
      );
      await press(tester, 'Send Code');
      await digits(tester, FakeAuthRepository.goodCode);
      expect(find.text(AuthMessages.notAdminOnWeb), findsOneWidget);
      expect(b.auth.isSignedIn, isFalse);
    });
  });

  group('Admin PIN', () {
    testWidgets('First login: choose a PIN, typed twice, with dots', (
      tester,
    ) async {
      final b = Browser();
      await b.open(tester);
      await logIn(tester);
      expect(find.text('Create Your PIN'), findsOneWidget);
      expect(find.text('Coming soon'), findsNothing);
      await tester.enterText(find.byKey(const Key('code-field')), '48');
      await tester.pump();
      expect(find.text('\u2022'), findsNWidgets(2));
      expect(find.text('4'), findsNothing);
      await digits(tester, '482915');
      await digits(tester, '111111');
      expect(find.textContaining("don't match"), findsOneWidget);
      await digits(tester, '482915');
      expect(find.text('Coming soon'), findsOneWidget);
      expect(b.store.data.values, isNot(contains('482915')));
    });

    testWidgets('Refresh asks for the PIN; the keyboard works at once', (
      tester,
    ) async {
      final b = await loggedIn(tester);
      await b.open(tester);
      expect(find.text('Enter Your PIN'), findsOneWidget);
      // The page is not even built behind the PIN.
      expect(find.text('Coming soon', skipOffstage: false), findsNothing);
      // Typing goes to the boxes without a click.
      final field = tester.widget<TextField>(
        find.byKey(const Key('code-field')),
      );
      expect(field.focusNode!.hasFocus, isTrue);
      await digits(tester, '111111');
      expect(find.text('Wrong PIN. Try again.'), findsOneWidget);
      await digits(tester, '482915');
      expect(find.text('Coming soon'), findsOneWidget);
    });

    testWidgets('PIN removed from the browser: the password is needed', (
      tester,
    ) async {
      final b = await loggedIn(tester);
      b.store.data.clear();
      await b.open(tester);
      expect(find.text('Sign In'), findsOneWidget);
      expect(b.auth.isSignedIn, isFalse);
    });

    testWidgets('PIN removed while locked: the password is needed', (
      tester,
    ) async {
      final b = await loggedIn(tester);
      await b.idle(tester, const Duration(minutes: 2));
      b.store.data.clear();
      await digits(tester, '111111');
      expect(find.text('Sign In'), findsOneWidget);
      expect(b.auth.isSignedIn, isFalse);
    });

    testWidgets('2 minutes without activity locks; the page is kept', (
      tester,
    ) async {
      final b = await loggedIn(tester);
      final page = tester.element(find.text('Coming soon'));
      await b.idle(tester, const Duration(minutes: 1, seconds: 50));
      expect(find.text('Coming soon'), findsOneWidget);
      await b.idle(tester, const Duration(seconds: 10));
      expect(find.text('Enter Your PIN'), findsOneWidget);
      expect(find.text('Coming soon'), findsNothing);
      await digits(tester, '482915');
      expect(tester.element(find.text('Coming soon')), same(page));
    });

    testWidgets('Keyboard activity starts the 2 minutes again', (tester) async {
      final b = await loggedIn(tester);
      await b.idle(tester, const Duration(seconds: 90));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await b.idle(tester, const Duration(seconds: 90));
      expect(find.text('Coming soon'), findsOneWidget);
      // Computer asleep for an hour: the first key must not count as here.
      b.time = b.time.add(const Duration(hours: 1));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pumpAndSettle();
      expect(find.text('Enter Your PIN'), findsOneWidget);
    });

    testWidgets('Left while choosing the first PIN: logged out', (
      tester,
    ) async {
      final b = Browser();
      await b.open(tester);
      await logIn(tester);
      await b.idle(tester, const Duration(minutes: 2));
      expect(find.text('Sign In'), findsOneWidget);
    });

    testWidgets('5th wrong PIN waits, 8th locks, the email code unlocks', (
      tester,
    ) async {
      final b = await loggedIn(tester);
      await b.open(tester);
      for (var i = 0; i < 5; i++) {
        await digits(tester, '111111');
      }
      expect(find.textContaining('Try again in 0:30'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byKey(const Key('code-field'))).enabled,
        isFalse,
      );
      // A refresh does not skip the wait.
      await b.open(tester);
      expect(find.textContaining('Try again in'), findsOneWidget);
      for (final wait in const [
        Duration(seconds: 30),
        Duration(minutes: 1),
        Duration(minutes: 5),
      ]) {
        b.clock.pass(wait);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        await digits(tester, '111111');
      }
      expect(find.text('PIN Locked'), findsOneWidget);
      await b.open(tester);
      expect(find.text('PIN Locked'), findsOneWidget);
      await press(tester, 'Email Me a Code');
      expect(b.auth.pinCodesSent, 1);
      await digits(tester, FakeAuthRepository.goodCode);
      expect(find.text('Set a New PIN'), findsOneWidget);
      await digits(tester, '135790');
      await digits(tester, '135790');
      expect(find.text('Coming soon'), findsOneWidget);
    });

    testWidgets('Forgot PIN left unfinished goes back to the PIN', (
      tester,
    ) async {
      final b = await loggedIn(tester);
      await b.open(tester);
      await press(tester, 'Forgot PIN?');
      await digits(tester, FakeAuthRepository.goodCode);
      expect(find.text('Set a New PIN'), findsOneWidget);
      await b.idle(tester, const Duration(minutes: 2));
      expect(find.byType(AdminEnterPin), findsOneWidget);
    });
  });

  group('Menu', () {
    testWidgets('Every page opens from the menu; Log Out signs out', (
      tester,
    ) async {
      final b = await loggedIn(tester);
      for (final name in [
        'Users',
        'Foods',
        'Dishes',
        'Workouts',
        'RAG Documents',
        'Admin Profile',
        'Dashboard',
      ]) {
        await tester.tap(find.byTooltip('Menu'));
        await tester.pumpAndSettle();
        await press(tester, name);
        expect(find.byType(Drawer), findsNothing);
        expect(find.text(name), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      expect(find.text('Pain Rules'), findsNothing);
      await press(tester, 'Log Out');
      expect(find.text('Sign In'), findsOneWidget);
      // Logging in again asks for this browser's PIN.
      await logIn(tester);
      expect(find.text('Enter Your PIN'), findsOneWidget);
      expect(b.auth.isSignedIn, isTrue);
    });

    testWidgets('Fits a phone-sized window', (tester) async {
      final b = await loggedIn(tester);
      await b.open(tester, size: const Size(320, 568));
      await digits(tester, '482915');
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      expect(find.text('Users'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
