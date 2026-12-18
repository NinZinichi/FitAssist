import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/core/router/app_router.dart';
import 'package:fitassist/core/theme/app_colors.dart';
import 'package:fitassist/core/theme/app_theme.dart';
import 'package:fitassist/core/widgets/gradient_button.dart';
import 'package:fitassist/features/onboarding/presentation/widgets/choice_widgets.dart';
import 'package:fitassist/features/auth/data/auth_providers.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/auth/domain/pin_lock.dart';
import 'package:fitassist/features/onboarding/data/onboarding_providers.dart';
import 'package:fitassist/features/onboarding/domain/sign_up_flow.dart';
import 'package:fitassist/main.dart';

import 'fake_auth_repository.dart';
import 'fake_onboarding.dart';
import 'fake_pin.dart';
import 'sign_up_flow_test_helpers.dart';

/// Starts the app with the pretend sign-in, on a phone-sized screen.
Future<FakeAuthRepository> startApp(
  WidgetTester tester, {
  bool isWeb = false,
  FakeAuthRepository? auth,
  MemoryPinStore? pinStore,
  FakeDeviceClock? clock,
  MemoryDraftStore? draftStore,
  FakeOnboardingRepository? onboarding,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  final fake = auth ?? FakeAuthRepository();
  final pin = PinLock(
    store: pinStore ?? MemoryPinStore(),
    clock: clock ?? FakeDeviceClock(),
    auth: fake,
    hasher: fastHasher,
  );
  await pin.load();
  final repo = onboarding ?? FakeOnboardingRepository();
  final flow = SignUpFlow(
    store: draftStore ?? MemoryDraftStore(),
    auth: fake,
    repo: repo,
  );
  await flow.load();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(fake),
        pinLockProvider.overrideWithValue(pin),
        onboardingRepositoryProvider.overrideWithValue(repo),
        signUpFlowProvider.overrideWithValue(flow),
      ],
      child: FitAssistApp(
        router: buildRouter(auth: fake, pin: pin, signUp: flow, isWeb: isWeb),
        pin: pin,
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

Future<void> tapKey(WidgetTester tester, Key key) async {
  final f = find.byKey(key);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> tapBack(WidgetTester tester) async {
  final f = find.text('←  Back').last;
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

  group('Sign up: Create Account (Step 1)', () {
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
      expect(auth.emailChecks, 0);
      expect(auth.lastSignUp, isNull);
    });

    testWidgets('A Good (not Strong) password is refused', (tester) async {
      final auth = await startApp(tester);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester, password: 'abcdefG1');
      expect(find.text('Good'), findsOneWidget);
      await tapText(tester, 'Continue');
      expect(find.textContaining('Password must be Strong'), findsOneWidget);
      expect(find.text('Step 1 of 7'), findsOneWidget);
      expect(auth.emailChecks, 0);
    });

    testWidgets(
      'A Strong password continues to Step 2; no account is made yet',
      (tester) async {
        final auth = await startApp(tester);
        await tapText(tester, 'Sign Up with Email');
        await fillSignUp(tester);
        expect(find.text('Strong'), findsOneWidget);
        // The phone number gets its dashes while typing.
        expect(find.text('0917-123-4567'), findsOneWidget);
        await tapText(tester, 'Continue');
        expect(find.text('Step 2 of 7'), findsOneWidget);
        expect(find.text('Physical Characteristics'), findsOneWidget);
        expect(auth.emailChecks, 1);
        expect(auth.lastSignUp, isNull);
        expect(auth.codesSent, 0);
      },
    );

    testWidgets("Passwords that don't match are refused", (tester) async {
      await startApp(tester);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester);
      await type(tester, 'confirm-password', 'abcdefG2');
      await tapText(tester, 'Continue');
      expect(find.text("Passwords don't match"), findsOneWidget);
      expect(find.text('Step 1 of 7'), findsOneWidget);
    });

    testWidgets('Email already used: said on Step 1, with a Log In button', (
      tester,
    ) async {
      await startApp(tester);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester);
      await type(tester, 'email', FakeAuthRepository.email);
      await tapText(tester, 'Continue');
      expect(find.text(AuthMessages.emailTaken), findsOneWidget);
      expect(find.text('Step 1 of 7'), findsOneWidget);

      await tapText(tester, 'Log In');
      expect(find.text('Forgot your password?'), findsOneWidget);
    });

    testWidgets('No internet during the email check says so', (tester) async {
      await startApp(tester, auth: FakeAuthRepository()..offline = true);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester);
      await tapText(tester, 'Continue');
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      expect(find.text('Step 1 of 7'), findsOneWidget);
    });

    testWidgets('Back on Step 1 asks, then removes the answers', (
      tester,
    ) async {
      final store = MemoryDraftStore();
      await startApp(tester, draftStore: store);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester);
      await tapText(tester, 'Continue');
      expect(store.json, isNotNull);
      await tapBack(tester);
      await tapBack(tester);
      expect(find.text('Leave sign up?'), findsOneWidget);
      await tapText(tester, 'Leave');
      expect(find.text('Sign Up with Email'), findsOneWidget);
      expect(store.json, isNull);
    });
  });

  group('Sign up: onboarding questions', () {
    testWidgets(
      'Step 2: Next stays off until answered; birthdate; live BMI (Asia-Pacific)',
      (tester) async {
        await startApp(tester);
        await tapText(tester, 'Sign Up with Email');
        await fillSignUp(tester);
        await tapText(tester, 'Continue');

        GradientButton next() =>
            tester.widget<GradientButton>(find.byKey(const Key('next')));
        expect(next().onPressed, isNull);
        expect(find.text('Choose Male or Female'), findsOneWidget);
        // No age box (birthdate instead), nothing chosen for the user.
        expect(find.text('Age'), findsNothing);
        expect(
          find.text('Enter your height and weight to see your BMI.'),
          findsOneWidget,
        );

        await tapText(tester, 'MALE');
        expect(find.text('Choose your birthdate'), findsWidgets);
        await pickBirthdate(tester, '06/15/2001');
        expect(find.textContaining('June 15, 2001'), findsOneWidget);
        expect(find.textContaining('years old'), findsOneWidget);

        await type(tester, 'height-cm', '170');
        await type(tester, 'weight', '70');
        await tester.pumpAndSettle();
        expect(find.text('24.2'), findsOneWidget);
        expect(find.text('Overweight'), findsOneWidget); // 23+ in Asia-Pacific
        expect(next().onPressed, isNotNull);

        await type(tester, 'weight', '66');
        await tester.pumpAndSettle();
        expect(find.text('22.8'), findsOneWidget);
        expect(find.text('Normal Weight'), findsOneWidget);

        await type(tester, 'height-cm', '99');
        await tester.pumpAndSettle();
        expect(find.text('Height must be 100 to 250 cm'), findsWidgets);
        expect(next().onPressed, isNull);
      },
    );

    testWidgets('Height in ft/in is saved as cm', (tester) async {
      final store = MemoryDraftStore()
        ..json = draftJson(
          fullDraft(step: 2)
            ..heightCmText = ''
            ..weightText = '70',
        );
      await startApp(tester, draftStore: store);
      await tapKey(tester, const Key('unit-ft'));
      await tester.pumpAndSettle();
      await type(tester, 'height-ft', '5');
      await type(tester, 'height-in', '7');
      await tester.pumpAndSettle();
      expect(find.text('Saved as 170.2 cm'), findsOneWidget);
      expect(find.text('24.2'), findsOneWidget);
    });

    testWidgets('Back from Step 2 shows Create Account still filled in', (
      tester,
    ) async {
      await startApp(tester);
      await tapText(tester, 'Sign Up with Email');
      await fillSignUp(tester);
      await tapText(tester, 'Continue');
      await tapBack(tester);
      expect(find.text('Step 1 of 7'), findsOneWidget);
      expect(find.text('Juan'), findsOneWidget);
      expect(find.text('new@test.local'), findsOneWidget);
    });

    testWidgets('Step 3: the 4 activity levels', (tester) async {
      await startApp(
        tester,
        draftStore: MemoryDraftStore()
          ..json = draftJson(fullDraft(step: 3)..activityFactor = null),
      );
      expect(find.text('Step 3 of 7'), findsOneWidget);
      for (final t in [
        'Inactive',
        'Somewhat active',
        'Active',
        'Very active',
      ]) {
        expect(find.text(t), findsOneWidget);
      }
      await tapText(tester, 'Somewhat active');
      await tapText(tester, 'Next');
      expect(find.text('Step 4 of 7'), findsOneWidget);
    });

    testWidgets(
      'Step 4: dumbbells need at least one weight; own weight added',
      (tester) async {
        await startApp(
          tester,
          draftStore: MemoryDraftStore()
            ..json = draftJson(fullDraft(step: 4)..equipment = null),
        );
        await tapText(tester, 'Bodyweight + Dumbbells');
        expect(
          find.text('Pick at least one dumbbell weight you own'),
          findsOneWidget,
        );
        await tapText(tester, '5 kg');
        await type(tester, 'dumbbell-custom', '7.5');
        await tapKey(tester, const Key('dumbbell-add'));
        await tester.pumpAndSettle();
        expect(find.text('7.5 kg'), findsOneWidget);
        await type(tester, 'dumbbell-custom', '200');
        await tapKey(tester, const Key('dumbbell-add'));
        await tester.pumpAndSettle();
        expect(find.text('A dumbbell must be 0.5 to 100 kg'), findsOneWidget);
        expect(find.byKey(const Key('missing-hint')), findsNothing);
        await tapText(tester, '6d');
        expect(find.text('6 Days / Week'), findsOneWidget);
      },
    );

    testWidgets('Step 5: "None" grays out the pain areas', (tester) async {
      await startApp(
        tester,
        draftStore: MemoryDraftStore()
          ..json = draftJson(fullDraft(step: 5)..noPain = false),
      );
      expect(find.text('Pick your pain areas, or None'), findsOneWidget);
      expect(find.text('Other'), findsNothing);
      await tapText(tester, 'Knee');
      Checkbox box(String key) => tester.widget<Checkbox>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(Checkbox),
        ),
      );
      expect(box('pain-knee').value, isTrue);

      await tapKey(tester, const Key('pain-none'));
      await tester.pumpAndSettle();
      expect(box('pain-knee').value, isFalse);
      expect(box('pain-knee').onChanged, isNull); // grayed out
      await tapKey(tester, const Key('pain-hip'));
      await tester.pumpAndSettle();
      expect(box('pain-hip').value, isFalse); // can't be clicked

      await tapKey(tester, const Key('pain-none'));
      await tester.pumpAndSettle();
      expect(box('pain-knee').onChanged, isNotNull); // back on
    });

    testWidgets('Step 5: "None" grays out the allergies (Others too)', (
      tester,
    ) async {
      await startApp(
        tester,
        draftStore: MemoryDraftStore()
          ..json = draftJson(fullDraft(step: 5)..noAllergies = false),
      );
      PillChoice pill(String key) =>
          tester.widget<PillChoice>(find.byKey(Key(key)));
      await tapKey(tester, const Key('allergy-eggs'));
      await tester.pumpAndSettle();
      expect(pill('allergy-eggs').selected, isTrue);

      await tapKey(tester, const Key('allergy-none'));
      await tester.pumpAndSettle();
      expect(pill('allergy-eggs').selected, isFalse);
      for (final k in [
        'seafood',
        'eggs',
        'dairy',
        'peanuts',
        'soy_gluten',
        'others',
      ]) {
        expect(pill('allergy-$k').enabled, isFalse, reason: k);
      }
      await tapKey(tester, const Key('allergy-dairy'));
      await tester.pumpAndSettle();
      expect(pill('allergy-dairy').selected, isFalse);
    });

    testWidgets('Step 5: typed allergy with foods to avoid (search)', (
      tester,
    ) async {
      await startApp(
        tester,
        draftStore: MemoryDraftStore()
          ..json = draftJson(fullDraft(step: 5)..noAllergies = false),
      );
      await tapKey(tester, const Key('allergy-others'));
      await tester.pumpAndSettle();
      expect(
        find.text('Type your other allergy and tap Add, or unselect Others'),
        findsOneWidget,
      );
      await type(tester, 'other-allergy', 'Sesame');
      await tapKey(tester, const Key('other-allergy-add'));
      await tester.pumpAndSettle();
      expect(find.text('Sesame'), findsOneWidget);
      expect(find.byKey(const Key('missing-hint')), findsNothing);

      await tapText(tester, 'Foods to avoid (optional)');
      await tester.enterText(find.byKey(const Key('food-search')), 'sesa');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Sesame seeds, dried (Linga)'), findsOneWidget);
      expect(find.text('Rice, well-milled, boiled (Kanin)'), findsNothing);
      await tapKey(tester, const Key('food-1'));
      await tester.pumpAndSettle();
      await tapKey(tester, const Key('foods-done'));
      await tester.pumpAndSettle();
      expect(find.text('1 food to avoid · Change'), findsOneWidget);
    });

    testWidgets('Step 6: only General Fitness, Muscle Gain, Fat Loss', (
      tester,
    ) async {
      await startApp(
        tester,
        draftStore: MemoryDraftStore()
          ..json = draftJson(fullDraft(step: 6)..goal = null),
      );
      expect(find.text('General Fitness'), findsOneWidget);
      expect(find.text('Muscle Gain'), findsOneWidget);
      expect(find.text('Fat Loss'), findsOneWidget);
      expect(find.text('Endurance'), findsNothing);
      await tapText(tester, 'Muscle Gain');
      await tapText(tester, 'Next');
      expect(find.text('Your Fitness Profile'), findsOneWidget);
      expect(find.text('Muscle Gain'), findsOneWidget);
    });
  });

  group('Sign up: Finish, code, saved', () {
    testWidgets(
      'Full flow: Create Account -> 5 questions -> summary -> Finish -> '
      'code -> answers saved -> Home with the PIN card',
      (tester) async {
        final store = MemoryDraftStore();
        final repo = FakeOnboardingRepository();
        final auth = await startApp(
          tester,
          draftStore: store,
          onboarding: repo,
        );
        await tapText(tester, 'Sign Up with Email');
        await fillSignUp(tester);
        await tapText(tester, 'Continue');

        // Step 2
        await tapText(tester, 'FEMALE');
        await pickBirthdate(tester, '06/15/2001');
        await type(tester, 'height-cm', '160');
        await type(tester, 'weight', '55');
        await tapText(tester, 'Next');
        // Step 3
        await tapText(tester, 'Active');
        await tapText(tester, 'Next');
        // Step 4
        await tapText(tester, 'Intermediate');
        await tapText(tester, 'Bodyweight + Dumbbells');
        await tapText(tester, '2 kg');
        await tapText(tester, '5 kg');
        await tapText(tester, '3d');
        await tapText(tester, 'Next');
        // Step 5
        await tapKey(tester, const Key('pain-knee'));
        await tester.pumpAndSettle();
        await tapKey(tester, const Key('allergy-none'));
        await tester.pumpAndSettle();
        await tapText(tester, 'Next');
        // Step 6
        await tapText(tester, 'General Fitness');
        await tapText(tester, 'Next');

        // Step 7: summary, nothing sent yet
        expect(find.text('Step 7 of 7'), findsOneWidget);
        expect(find.text('Juan Dela Cruz'), findsOneWidget);
        expect(find.textContaining('Female • '), findsOneWidget);
        expect(find.textContaining('160 cm • 55 kg'), findsOneWidget);
        expect(find.text('21.5'), findsOneWidget);
        expect(find.text('Knee'), findsOneWidget);
        expect(find.text('2, 5 kg'), findsOneWidget);
        expect(find.text('Daily Target'), findsNothing);
        expect(auth.lastSignUp, isNull);

        await tapText(tester, 'Finish');
        expect(auth.lastSignUp?.email, 'new@test.local');
        expect(auth.lastSignUp?.contactNumber, '09171234567');
        expect(auth.lastSignUp?.middleName, '');
        expect(find.text('Verify Your Email'), findsOneWidget);
        expect(find.text('Resend code in 60 s'), findsOneWidget);

        await tester.enterText(find.byKey(const Key('code-field')), '111111');
        await tester.pumpAndSettle();
        expect(find.text('That code is wrong or has expired.'), findsOneWidget);
        expect(repo.saved, isNull);

        await tester.enterText(
          find.byKey(const Key('code-field')),
          FakeAuthRepository.goodCode,
        );
        await tester.pumpAndSettle();
        expect(repo.saved?['sex'], 'female');
        expect(repo.saved?['heightCm'], '160');
        expect(repo.saved?['activity'], 1.55);
        expect(repo.saved?['level'], 'intermediate');
        expect(repo.saved?['dumbbells'], [2.0, 5.0]);
        expect(repo.saved?['days'], 3);
        expect(repo.saved?['pain'], ['knee']);
        expect(repo.saved?['noAllergies'], isTrue);
        expect(repo.saved?['goal'], 'general_fitness');
        expect(store.json, isNull); // removed from the phone once saved
        expect(find.text('Hi, Juan!'), findsOneWidget);
        expect(find.byKey(const Key('pin-reminder')), findsOneWidget);
        expect(find.text('Create Account PIN'), findsNothing);
      },
    );

    testWidgets('Email taken while answering: said at Finish; Change email', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..takenEmails.add('new@test.local');
      await startApp(
        tester,
        auth: auth,
        draftStore: MemoryDraftStore()..json = draftJson(fullDraft()),
      );
      await tapText(tester, 'Finish');
      expect(find.text(AuthMessages.emailTaken), findsOneWidget);
      await tapText(tester, 'Change email');
      expect(find.text('Step 1 of 7'), findsOneWidget);
      expect(find.text('new@test.local'), findsOneWidget);
      expect(find.text('Juan'), findsOneWidget);
    });

    testWidgets('App closed on Step 4: opens again at Step 4 with answers', (
      tester,
    ) async {
      await startApp(
        tester,
        draftStore: MemoryDraftStore()..json = draftJson(fullDraft(step: 4)),
      );
      expect(find.text('Step 4 of 7'), findsOneWidget);
      expect(find.text('4 Days / Week'), findsOneWidget);
      await tapBack(tester);
      expect(find.text('Step 3 of 7'), findsOneWidget);
    });

    testWidgets('App closed at the code screen: opens there; code -> Home', (
      tester,
    ) async {
      final store = MemoryDraftStore()
        ..json = draftJson(fullDraft(codeSent: true));
      final repo = FakeOnboardingRepository();
      await startApp(tester, draftStore: store, onboarding: repo);
      expect(find.text('Verify Your Email'), findsOneWidget);
      expect(find.textContaining('new@test.local'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('code-field')),
        FakeAuthRepository.goodCode,
      );
      await tester.pumpAndSettle();
      expect(repo.saved?['goal'], 'fat_loss');
      expect(find.text('Hi, Juan!'), findsOneWidget);
    });

    testWidgets('Back on the code screen returns to the summary', (
      tester,
    ) async {
      await startApp(
        tester,
        draftStore: MemoryDraftStore()
          ..json = draftJson(fullDraft(codeSent: true)),
      );
      await tapBack(tester);
      expect(find.text('Your Fitness Profile'), findsOneWidget);
    });

    testWidgets('Saving fails: says so, Try again works', (tester) async {
      final repo = FakeOnboardingRepository()..failSave = true;
      await startApp(
        tester,
        draftStore: MemoryDraftStore()
          ..json = draftJson(fullDraft(codeSent: true)),
        onboarding: repo,
      );
      await tester.enterText(
        find.byKey(const Key('code-field')),
        FakeAuthRepository.goodCode,
      );
      await tester.pumpAndSettle();
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      expect(find.text('Hi, Juan!'), findsNothing);

      repo.failSave = false;
      await tapText(tester, 'Try again');
      expect(repo.saveTries, 2);
      expect(find.text('Hi, Juan!'), findsOneWidget);
    });

    testWidgets('Logging in to another account does not use the answers', (
      tester,
    ) async {
      final repo = FakeOnboardingRepository();
      // Answers for new@test.local wait on the phone; Juan logs in instead.
      final auth = FakeAuthRepository()..signedIn = true;
      await startApp(
        tester,
        auth: auth,
        draftStore: MemoryDraftStore()
          ..json = draftJson(fullDraft(codeSent: true)),
        onboarding: repo,
      );
      expect(find.text('Hi, Juan!'), findsOneWidget);
      expect(repo.saveTries, 0);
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
      expect(find.text('Verify Your Email'), findsOneWidget);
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

  group('PIN', () {
    const goodPin = '246810';

    /// A phone that already has Juan's PIN saved (and [wrongTries] wrong
    /// PINs in a row so far).
    Future<MemoryPinStore> phoneWithPin({int wrongTries = 0}) async {
      final store = MemoryPinStore();
      final auth = FakeAuthRepository()..signedIn = true;
      final lock = PinLock(
        store: store,
        clock: FakeDeviceClock(),
        auth: auth,
        hasher: fastHasher,
      );
      await lock.load();
      await lock.setPin(goodPin);
      if (wrongTries > 0) store.data[PinLock.kWrong] = '$wrongTries';
      if (wrongTries >= 8) store.data[PinLock.kLocked] = 'true';
      return store;
    }

    Future<void> press(WidgetTester tester, String digits) async {
      for (final d in digits.split('')) {
        final key = find.byKey(Key('pin-key-$d'));
        await tester.ensureVisible(key);
        await tester.tap(key);
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('No PIN yet: Home shows the reminder, PIN not asked', (
      tester,
    ) async {
      await startApp(tester, auth: FakeAuthRepository()..signedIn = true);
      expect(find.text('Hi, Juan!'), findsOneWidget);
      expect(find.byKey(const Key('pin-reminder')), findsOneWidget);
    });

    testWidgets('Sign up does not ask for a PIN', (tester) async {
      // Answered everything and tapped Finish: now at the code screen.
      await startApp(
        tester,
        draftStore: MemoryDraftStore()
          ..json = draftJson(fullDraft(codeSent: true)),
      );
      await tester.enterText(
        find.byKey(const Key('code-field')),
        FakeAuthRepository.goodCode,
      );
      await tester.pumpAndSettle();
      expect(find.text('Hi, Juan!'), findsOneWidget);
      expect(find.text('Create Account PIN'), findsNothing);
      expect(find.byKey(const Key('pin-reminder')), findsOneWidget);
    });

    testWidgets('Set Up PIN: typed twice -> saved, reminder gone', (
      tester,
    ) async {
      final store = MemoryPinStore();
      await startApp(
        tester,
        auth: FakeAuthRepository()..signedIn = true,
        pinStore: store,
      );
      await tapText(tester, 'Set Up PIN');
      expect(find.text('Create Account PIN'), findsOneWidget);

      await press(tester, goodPin);
      await press(tester, '135790');
      expect(find.text("PINs don't match"), findsOneWidget);
      await tapText(tester, 'Confirm PIN');
      expect(find.text("The PINs don't match. Try again."), findsOneWidget);
      expect(store.data[PinLock.kHash], isNull);

      await press(tester, goodPin);
      expect(find.text('PINs match'), findsOneWidget);
      await tapText(tester, 'Confirm PIN');
      expect(find.text('Hi, Juan!'), findsOneWidget);
      expect(find.byKey(const Key('pin-reminder')), findsNothing);
      expect(store.data[PinLock.kHash], isNotNull);
      expect(store.data.values.join(), isNot(contains(goodPin)));
    });

    testWidgets('App opens with a PIN: asked; wrong, then right -> Home', (
      tester,
    ) async {
      await startApp(
        tester,
        auth: FakeAuthRepository()..signedIn = true,
        pinStore: await phoneWithPin(),
      );
      expect(find.text('Enter Account PIN'), findsOneWidget);
      expect(find.text('Log Out'), findsNothing);
      expect(find.byType(BackButton), findsNothing);

      await press(tester, '111111');
      expect(find.text('Wrong PIN. Try again.'), findsOneWidget);
      await press(tester, goodPin);
      expect(find.text('Hi, Juan!'), findsOneWidget);
    });

    testWidgets('Log in with the password: PIN asked too', (tester) async {
      await startApp(tester, pinStore: await phoneWithPin());
      await tapText(tester, 'Log In');
      await type(tester, 'email', FakeAuthRepository.email);
      await type(tester, 'password', FakeAuthRepository.password);
      await tapText(tester, 'Log In');
      expect(find.text('Enter Account PIN'), findsOneWidget);
      await press(tester, goodPin);
      expect(find.text('Hi, Juan!'), findsOneWidget);
    });

    testWidgets('5th wrong PIN: keypad grayed with a countdown', (
      tester,
    ) async {
      final clock = FakeDeviceClock();
      await startApp(
        tester,
        auth: FakeAuthRepository()..signedIn = true,
        pinStore: await phoneWithPin(wrongTries: 4),
        clock: clock,
      );
      Offset where(String text) => tester.getCenter(find.text(text));
      final unlockBefore = where('Unlock Account');
      final forgotBefore = where('Forgot PIN?');

      await press(tester, '111111');
      expect(find.text('Too many wrong tries. Try again in 0:30.'), findsOne);
      // The message does not push the buttons down.
      expect(where('Unlock Account'), unlockBefore);
      expect(where('Forgot PIN?'), forgotBefore);

      // Keys do nothing during the wait.
      await press(tester, goodPin);
      expect(find.text('Enter Account PIN'), findsOneWidget);

      clock.pass(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Too many wrong tries. Try again in 0:20.'), findsOne);

      clock.pass(const Duration(seconds: 20));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pin-wait')), findsNothing);
      // When the wait ends, the buttons stay where they were.
      expect(where('Unlock Account'), unlockBefore);
      expect(where('Forgot PIN?'), forgotBefore);
      await press(tester, goodPin);
      expect(find.text('Hi, Juan!'), findsOneWidget);
    });

    testWidgets('7th wrong: 5 min wait and a last-try warning', (tester) async {
      await startApp(
        tester,
        auth: FakeAuthRepository()..signedIn = true,
        pinStore: await phoneWithPin(wrongTries: 6),
      );
      await press(tester, '111111'); // 7th: 5 min wait
      expect(find.textContaining('Try again in 5:00.'), findsOne);
      expect(find.textContaining('The next wrong PIN locks it.'), findsOne);
    });

    testWidgets('Locked: email code -> Set a New PIN -> Home', (tester) async {
      final auth = FakeAuthRepository()..signedIn = true;
      final store = await phoneWithPin(wrongTries: 8);
      await startApp(tester, auth: auth, pinStore: store);
      expect(find.textContaining('Your PIN is locked'), findsOneWidget);
      expect(find.byKey(const Key('pin-key-1')), findsNothing);

      await tapText(tester, 'Email Me a Code');
      expect(auth.pinCodesSent, 1);
      expect(find.text('Enter PIN Reset Code'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('code-field')), '000000');
      await tester.pumpAndSettle();
      expect(find.text('That code is wrong or has expired.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('code-field')),
        FakeAuthRepository.goodCode,
      );
      await tester.pumpAndSettle();
      expect(find.text('Set a New PIN'), findsOneWidget);

      await press(tester, '135790');
      await press(tester, '135790');
      await tapText(tester, 'Confirm PIN');
      expect(find.text('Hi, Juan!'), findsOneWidget);
      expect(store.data[PinLock.kLocked], isNull);
      expect(store.data[PinLock.kWrong], isNull);
    });

    testWidgets('Back on Set a New PIN keeps the lock', (tester) async {
      await startApp(
        tester,
        auth: FakeAuthRepository()..signedIn = true,
        pinStore: await phoneWithPin(wrongTries: 8),
      );
      await tapText(tester, 'Email Me a Code');
      await tester.enterText(
        find.byKey(const Key('code-field')),
        FakeAuthRepository.goodCode,
      );
      await tester.pumpAndSettle();
      await tapText(tester, '←  Back');
      expect(find.textContaining('Your PIN is locked'), findsOneWidget);
    });

    testWidgets('Forgot PIN link -> email code screen', (tester) async {
      final auth = FakeAuthRepository()..signedIn = true;
      await startApp(tester, auth: auth, pinStore: await phoneWithPin());
      await tapText(tester, 'Forgot PIN?');
      expect(auth.pinCodesSent, 1);
      expect(find.text('Enter PIN Reset Code'), findsOneWidget);
    });

    testWidgets('Away 5+ minutes: PIN asked again; under 5: not', (
      tester,
    ) async {
      final clock = FakeDeviceClock();
      await startApp(
        tester,
        auth: FakeAuthRepository()..signedIn = true,
        pinStore: await phoneWithPin(),
        clock: clock,
      );
      await press(tester, goodPin);
      expect(find.text('Hi, Juan!'), findsOneWidget);

      Future<void> away(Duration d) async {
        for (final s in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        await tester.pump();
        clock.pass(d);
        for (final s in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        await tester.pumpAndSettle();
      }

      await away(const Duration(minutes: 4, seconds: 59));
      expect(find.text('Hi, Juan!'), findsOneWidget);
      await away(const Duration(minutes: 5));
      expect(find.text('Enter Account PIN'), findsOneWidget);
    });
  });
}
