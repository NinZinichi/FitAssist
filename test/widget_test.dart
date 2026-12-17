import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/core/router/app_router.dart';
import 'package:fitassist/core/theme/app_colors.dart';
import 'package:fitassist/core/theme/app_theme.dart';
import 'package:fitassist/core/widgets/gradient_button.dart';
import 'package:fitassist/features/auth/data/auth_providers.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/main.dart';

import 'fake_auth_repository.dart';

/// Starts the app with the pretend sign-in, on a phone-sized screen.
Future<FakeAuthRepository> startApp(
  WidgetTester tester, {
  bool isWeb = false,
  FakeAuthRepository? auth,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  final fake = auth ?? FakeAuthRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: FitAssistApp(
        router: buildRouter(auth: fake, isWeb: isWeb),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String key, String text) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

Future<void> fillSignUp(WidgetTester tester, {String? password}) async {
  await type(tester, 'first-name', 'Juan');
  await type(tester, 'last-name', 'Dela Cruz');
  await type(tester, 'contact', '09171234567');
  await type(tester, 'email', 'new@test.local');
  await type(tester, 'password', password ?? 'abcdeF1!');
  await type(tester, 'confirm-password', password ?? 'abcdeF1!');
}

void main() {
  group('Start', () {
    testWidgets('Phone, signed out: Welcome screen', (tester) async {
      await startApp(tester);
      expect(find.text('FitAssist'), findsOneWidget);
      expect(find.text('Sign Up with Email'), findsOneWidget);
      expect(find.text('Log In'), findsOneWidget);
    });

    testWidgets('Phone, already signed in: Home', (tester) async {
      await startApp(tester, auth: FakeAuthRepository()..signedIn = true);
      expect(find.text('Hi, Juan!'), findsOneWidget);
    });

    testWidgets('Web: admin start screen', (tester) async {
      await startApp(tester, isWeb: true);
      expect(find.text('FitAssist Admin'), findsOneWidget);
    });

    testWidgets('Without env/dev.json the app explains what to do', (
      tester,
    ) async {
      await tester.pumpWidget(const MissingConfigApp());
      expect(find.textContaining('Missing app settings'), findsOneWidget);
    });
  });

  group('Sign up', () {
    testWidgets('Empty form shows what is missing and sends nothing', (
      tester,
    ) async {
      final auth = await startApp(tester);
      await tapText(tester, 'Sign Up with Email');
      expect(find.text('Step 1 of 7'), findsOneWidget);
      expect(find.text('Username'), findsNothing);

      await tapText(tester, 'Continue');
      expect(find.text('Enter your first name'), findsOneWidget);
      expect(find.text('Enter your last name'), findsOneWidget);
      expect(find.text('Enter your mobile number'), findsOneWidget);
      expect(find.text('Enter your email'), findsOneWidget);
      expect(find.text('Enter a password'), findsOneWidget);
      expect(auth.lastSignUp, isNull);
    });

    testWidgets('A Good (not Strong) password is refused', (tester) async {
      final auth = await startApp(tester);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester, password: 'abcdefG1');
      expect(find.text('Good'), findsOneWidget);
      await tapText(tester, 'Continue');
      expect(find.textContaining('Password must be Strong'), findsOneWidget);
      expect(auth.lastSignUp, isNull);
    });

    testWidgets('A Strong password shows Strong and continues', (tester) async {
      final auth = await startApp(tester);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester);
      expect(find.text('Strong'), findsOneWidget);
      await tapText(tester, 'Continue');
      expect(auth.lastSignUp, isNotNull);
    });

    testWidgets("Passwords that don't match are refused", (tester) async {
      final auth = await startApp(tester);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester);
      await type(tester, 'confirm-password', 'abcdefG2');
      await tapText(tester, 'Continue');
      expect(find.text("Passwords don't match"), findsOneWidget);
      expect(auth.lastSignUp, isNull);
    });

    testWidgets('Full flow: details -> wrong code -> right code -> Home', (
      tester,
    ) async {
      final auth = await startApp(tester);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester);
      // The phone number gets its dashes while typing.
      expect(find.text('0917-123-4567'), findsOneWidget);
      await tapText(tester, 'Continue');

      expect(auth.lastSignUp?.contactNumber, '09171234567');
      expect(auth.lastSignUp?.firstName, 'Juan');
      expect(auth.lastSignUp?.middleName, '');
      expect(find.text('Confirm Your Email'), findsOneWidget);
      expect(find.text('Resend code in 60 s'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('code-field')), '111111');
      await tester.pumpAndSettle();
      expect(find.text('That code is wrong or has expired.'), findsOneWidget);
      expect(auth.signedIn, isFalse);

      await tester.enterText(find.byKey(const Key('code-field')), '123456');
      await tester.pumpAndSettle();
      expect(auth.signedIn, isTrue);
      expect(find.text('Hi, Juan!'), findsOneWidget);
    });

    testWidgets('Email already used shows a message', (tester) async {
      await startApp(tester);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester);
      await type(tester, 'email', FakeAuthRepository.email);
      await tapText(tester, 'Continue');
      expect(find.textContaining('already exists'), findsOneWidget);
    });
  });

  group('Log in and out', () {
    testWidgets('Wrong password shows a message', (tester) async {
      await startApp(tester);
      await tapText(tester, 'Log In');
      await type(tester, 'email', FakeAuthRepository.email);
      await type(tester, 'password', 'wrongPass1');
      await tapText(tester, 'Log In');
      expect(find.text('Wrong email or password.'), findsOneWidget);
    });

    testWidgets('Right password -> Home; Log Out -> Welcome', (tester) async {
      final auth = await startApp(tester);
      await tapText(tester, 'Log In');
      await type(tester, 'email', FakeAuthRepository.email);
      await type(tester, 'password', FakeAuthRepository.password);
      await tapText(tester, 'Log In');
      expect(find.text('Hi, Juan!'), findsOneWidget);

      await tapText(tester, 'Log Out');
      expect(auth.signedIn, isFalse);
      expect(find.text('Sign Up with Email'), findsOneWidget);
    });

    testWidgets('Email never confirmed -> new code screen', (tester) async {
      final auth = await startApp(
        tester,
        auth: FakeAuthRepository()..emailConfirmed = false,
      );
      await tapText(tester, 'Log In');
      await type(tester, 'email', FakeAuthRepository.email);
      await type(tester, 'password', FakeAuthRepository.password);
      await tapText(tester, 'Log In');
      expect(find.text('Confirm Your Email'), findsOneWidget);
      expect(find.textContaining("isn't confirmed yet"), findsOneWidget);
      expect(auth.codesSent, 1);
    });

    testWidgets('Admin account is not let in on the phone', (tester) async {
      final auth = await startApp(
        tester,
        auth: FakeAuthRepository()..isAdmin = true,
      );
      await tapText(tester, 'Log In');
      await type(tester, 'email', FakeAuthRepository.email);
      await type(tester, 'password', FakeAuthRepository.password);
      await tapText(tester, 'Log In');
      expect(find.text(AuthMessages.adminOnPhone), findsOneWidget);
      expect(auth.signedIn, isFalse);
    });
  });

  group('Forgot password', () {
    testWidgets('Email -> code -> new password -> Home', (tester) async {
      final auth = await startApp(tester);
      await tapText(tester, 'Forgot your password?');
      await type(tester, 'email', FakeAuthRepository.email);
      await tapText(tester, 'Send Code');
      expect(find.text('Enter Reset Code'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('code-field')), '123456');
      await tester.pumpAndSettle();
      expect(find.text('New Password'), findsWidgets);

      await type(tester, 'password', 'newPass12');
      await type(tester, 'confirm-password', 'newPass12');
      await tapText(tester, 'Save Password');
      expect(find.textContaining('Password must be Strong'), findsOneWidget);
      expect(auth.newPassword, isNull);

      await type(tester, 'password', 'newPass1!');
      await type(tester, 'confirm-password', 'newPass1!');
      await tapText(tester, 'Save Password');
      expect(auth.newPassword, 'newPass1!');
      expect(find.text('Hi, Juan!'), findsOneWidget);
    });

    testWidgets('Wrong reset code shows a message (no crash)', (tester) async {
      final auth = await startApp(
        tester,
        auth: FakeAuthRepository()..noisy = true,
      );
      await tapText(tester, 'Forgot your password?');
      await type(tester, 'email', FakeAuthRepository.email);
      await tapText(tester, 'Send Code');
      await tester.enterText(find.byKey(const Key('code-field')), '111111');
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Enter Reset Code'), findsOneWidget);
      expect(find.text('That code is wrong or has expired.'), findsOneWidget);
      expect(auth.signedIn, isFalse);
    });

    testWidgets('Back on New Password cancels and signs out', (tester) async {
      final auth = await startApp(tester);
      await tapText(tester, 'Forgot your password?');
      await type(tester, 'email', FakeAuthRepository.email);
      await tapText(tester, 'Send Code');
      await tester.enterText(find.byKey(const Key('code-field')), '123456');
      await tester.pumpAndSettle();

      await tapText(tester, '←  Back');
      expect(auth.signedIn, isFalse);
      expect(find.text('Sign Up with Email'), findsOneWidget);
    });
  });

  group('Look', () {
    test('Theme uses the mockup Aurora colors and the Inter font', () {
      final theme = AppTheme.dark();
      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.primary, const Color(0xFFB4E7DA)); // mint
      expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(theme.colorScheme.surface, AppColors.card);
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Inter');
      expect(AppColors.buttonGradient.colors, const [
        Color(0xFF2F2464), // violet
        Color(0xFF5B92B8), // steel blue
        Color(0xFFB4E7DA), // mint
      ]);
    });

    testWidgets('Main button can be tapped and turned off', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Column(
              children: [
                GradientButton(label: 'Continue', onPressed: () => taps++),
                const GradientButton(label: 'Off', onPressed: null),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('Continue'));
      await tester.tap(find.text('Off'));
      expect(taps, 1);
    });
  });
}
