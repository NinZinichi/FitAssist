import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fitassist/core/router/app_router.dart';
import 'package:fitassist/features/auth/data/auth_providers.dart';
import 'package:fitassist/features/auth/domain/pin_lock.dart';
import 'package:fitassist/features/coach/data/coach_providers.dart';
import 'package:fitassist/features/nutrition/data/nutrition_providers.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_controller.dart';
import 'package:fitassist/features/onboarding/data/onboarding_providers.dart';
import 'package:fitassist/features/onboarding/domain/sign_up_flow.dart';
import 'package:fitassist/features/profile/data/profile_providers.dart';
import 'package:fitassist/features/profile/domain/profile_controller.dart';
import 'package:fitassist/features/profile/presentation/profile_settings_screen.dart';
import 'package:fitassist/features/workout/data/workout_providers.dart';
import 'package:fitassist/features/workout/domain/workout_controller.dart';
import 'package:fitassist/main.dart';

import 'fake_auth_repository.dart';
import 'fake_coach.dart';
import 'fake_nutrition.dart';
import 'fake_onboarding.dart';
import 'fake_pin.dart';
import 'fake_profile.dart';
import 'fake_workout.dart';

/// Starts the app with the pretend sign-in, on a phone-sized screen.
Future<FakeAuthRepository> startApp(
  WidgetTester tester, {
  bool isWeb = false,
  FakeAuthRepository? auth,
  MemoryPinStore? pinStore,
  FakeDeviceClock? clock,
  MemoryDraftStore? draftStore,
  FakeOnboardingRepository? onboarding,
  FakeProfileRepository? profile,
  PhotoPicker? photoPicker,
  FakeWorkoutRepository? workout,
  MemoryWorkoutStore? workoutStore,
  FakeWorkoutDevice? device,
  FakeClock? workoutClock,
  FakeNutritionRepository? nutrition,
  FakeCoachRepository? coach,
  bool settle = true,
  List<Override> extraOverrides = const [],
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
        if (photoPicker != null)
          photoPickerProvider.overrideWithValue(photoPicker),
        profileControllerProvider.overrideWithValue(
          ProfileController(
            repo: profile ?? FakeProfileRepository(auth: fake),
            auth: fake,
          ),
        ),
        workoutControllerProvider.overrideWithValue(
          WorkoutController(
            repo: workout ?? FakeWorkoutRepository(),
            auth: fake,
            store: workoutStore ?? MemoryWorkoutStore(),
            device: device ?? FakeWorkoutDevice(),
            now: workoutClock?.call,
          ),
        ),
        nutritionControllerProvider.overrideWithValue(
          NutritionController(
            repo: nutrition ?? FakeNutritionRepository(now: workoutClock?.call),
            auth: fake,
            now: workoutClock?.call,
          ),
        ),
        coachRepositoryProvider.overrideWithValue(
          coach ?? FakeCoachRepository(),
        ),
        ...extraOverrides,
      ],
      child: FitAssistApp(
        router: buildRouter(auth: fake, pin: pin, signUp: flow, isWeb: isWeb),
        pin: pin,
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }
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
