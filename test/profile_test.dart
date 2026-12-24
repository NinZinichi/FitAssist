import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/core/utils/dumbbell_plates.dart';
import 'package:fitassist/core/utils/ph_date.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/auth/domain/pin_lock.dart';
import 'package:fitassist/features/onboarding/domain/sign_up_draft.dart';
import 'package:fitassist/features/profile/data/phone_files.dart';
import 'package:fitassist/features/profile/domain/user_profile.dart';
import 'package:fitassist/features/profile/presentation/profile_settings_screen.dart';
import 'package:fitassist/main.dart';

import 'app_test_helpers.dart';
import 'fake_auth_repository.dart';
import 'fake_nutrition.dart';
import 'fake_onboarding.dart';
import 'fake_pin.dart';
import 'fake_profile.dart';
import 'fake_workout.dart';
import 'sign_up_flow_test_helpers.dart';

/// Juan, signed in, with the made-up TEST answers (SPEC worked example).
Future<FakeProfileRepository> openHome(
  WidgetTester tester, {
  UserProfile? profile,
  FakeAuthRepository? auth,
  MemoryPinStore? pinStore,
  PhotoPicker? photoPicker,
  MemoryDraftStore? draftStore,
  MemoryWorkoutStore? workoutStore,
  Future<void> Function()? clearFiles,
}) async {
  final a = auth ?? (FakeAuthRepository()..signedIn = true);
  final repo = FakeProfileRepository(profile: profile, auth: a);
  await startApp(
    tester,
    auth: a,
    profile: repo,
    pinStore: pinStore,
    photoPicker: photoPicker,
    draftStore: draftStore,
    workoutStore: workoutStore,
    extraOverrides: [
      if (clearFiles != null)
        clearTemporaryFilesProvider.overrideWithValue(clearFiles),
    ],
  );
  return repo;
}

Future<void> openProfile(WidgetTester tester) =>
    tapKey(tester, const Key('open-profile'));

String textOf(WidgetTester tester, Key key) =>
    (tester.widget(find.byKey(key)) as Text).data!;

UserProfile juanWith({String? goal, double? weight}) {
  final j = FakeProfileRepository.juan();
  return UserProfile(
    id: j.id,
    email: j.email,
    firstName: j.firstName,
    lastName: j.lastName,
    contact: j.contact,
    sex: j.sex,
    birthdate: j.birthdate,
    heightCm: j.heightCm,
    weightKg: weight ?? j.weightKg,
    activityFactor: j.activityFactor,
    fitnessLevel: j.fitnessLevel,
    equipment: j.equipment,
    daysPerWeek: j.daysPerWeek,
    goal: goal ?? j.goal,
    onboardingCompleted: true,
  );
}

void main() {
  testWidgets('The profile picture is on every tab and opens Profile', (
    tester,
  ) async {
    await openHome(tester, profile: FakeProfileRepository.juan());
    for (final tab in ['home', 'workout', 'meals', 'coach', 'reports']) {
      await tapKey(tester, Key('tab-$tab'));
      expect(find.byKey(const Key('open-profile')), findsOneWidget);
      expect(find.byKey(const Key('avatar-initials')), findsOneWidget);
      await openProfile(tester);
      expect(find.byKey(const Key('log-out')), findsOneWidget, reason: tab);
      await tapText(tester, '←  Back');
      expect(find.byKey(const Key('log-out')), findsNothing, reason: tab);
    }
  });

  group('Home', () {
    testWidgets('Greeting, Fitness Profile card and today\'s calories', (
      tester,
    ) async {
      await openHome(tester);
      expect(find.text('Hey, Juan!'), findsOneWidget);
      expect(find.byKey(const Key('avatar-initials')), findsOneWidget);
      expect(find.text('JD'), findsOneWidget);
      expect(find.text('170 cm'), findsOneWidget);
      expect(find.text('70 kg'), findsOneWidget);
      expect(find.text('24.2 • Overweight'), findsOneWidget);
      expect(find.text('4 Days / Week'), findsOneWidget);
      expect(find.text('25 yrs old'), findsOneWidget);
      expect(find.text('Beginner'), findsOneWidget);
      // SPEC worked example: 2,046 kcal, protein 112 g, fat 57 g, carbs 272 g.
      expect(textOf(tester, const Key('calories-eaten')), '0');
      expect(textOf(tester, const Key('calories-target')), '/ 2,046 kcal');
      expect(textOf(tester, const Key('macro-Protein')), '0 / 112 g');
      expect(textOf(tester, const Key('macro-Fat')), '0 / 57 g');
      expect(textOf(tester, const Key('macro-Carbs')), '0 / 272 g');
      // 2.6: Today's plan and Workout Overview; 2.7: Weekly Calories (real
      // numbers, 0 with nothing logged).
      expect(find.text('Workout Overview'), findsOneWidget);
      expect(find.text('Weekly Calories'), findsOneWidget);
      expect(textOf(tester, const Key('weekly-average')), 'Avg 0 kcal');
    });

    testWidgets('General Fitness gets the exact daily calories (+0)', (
      tester,
    ) async {
      await openHome(tester, profile: juanWith(goal: 'general_fitness'));
      expect(textOf(tester, const Key('calories-target')), '/ 2,546 kcal');
      expect(textOf(tester, const Key('macro-Protein')), '0 / 84 g');
    });

    testWidgets('Muscle Gain: +250 kcal', (tester) async {
      await openHome(tester, profile: juanWith(goal: 'muscle_gain'));
      expect(textOf(tester, const Key('calories-target')), '/ 2,796 kcal');
    });

    testWidgets('Calories eaten today come from the food log', (tester) async {
      final a = FakeAuthRepository()..signedIn = true;
      final food = FakeNutritionRepository()
        ..seed(TestFoods.chicken, PhDate.today(), grams: 150) // 390 kcal
        ..seed(TestFoods.rice, PhDate.today(), cups: 1) // 206 kcal
        ..seed(
          TestFoods.banana,
          PhDate.today().subtract(const Duration(days: 1)),
          grams: 100,
        ); // yesterday: not today
      await startApp(tester, auth: a, nutrition: food);
      expect(textOf(tester, const Key('calories-eaten')), '596');
      // Protein 37.5 + 3.1 = 40.6 g of 112 g.
      expect(textOf(tester, const Key('macro-Protein')), '41 / 112 g');
    });

    testWidgets('Fitness Profile card opens Physical Characteristics', (
      tester,
    ) async {
      final repo = await openHome(tester);
      await tapKey(tester, const Key('fitness-profile-card'));
      expect(find.text('Physical Characteristics'), findsOneWidget);
      expect(find.text('Save Changes'), findsOneWidget);
      expect(find.textContaining('Step '), findsNothing);
      await tester.enterText(find.byKey(const Key('height-cm')), '175');
      await tester.pump();
      await tapText(tester, 'Save Changes');
      expect(repo.calls, contains('saveBody'));
      expect(repo.weightsSaved, isEmpty); // weight unchanged: not saved again
      expect(find.text('Hey, Juan!'), findsOneWidget);
      expect(find.text('175 cm'), findsOneWidget);
    });

    testWidgets('No internet: says so, Try Again loads', (tester) async {
      final a = FakeAuthRepository()..signedIn = true;
      final repo = FakeProfileRepository(auth: a)..offline = true;
      final workout = FakeWorkoutRepository()..offline = true;
      await startApp(tester, auth: a, profile: repo, workout: workout);
      expect(find.byKey(const Key('home-error')), findsOneWidget);
      workout.offline = false;
      repo.offline = false;
      await tapText(tester, 'Try Again');
      expect(find.byKey(const Key('fitness-profile-card')), findsOneWidget);
      // The workouts are loaded again too.
      expect(find.byKey(const Key('today-plan-card')), findsOneWidget);
    });

    testWidgets('Slow internet: gray shapes, a message, then Try Again', (
      tester,
    ) async {
      final a = FakeAuthRepository()..signedIn = true;
      final repo = FakeProfileRepository(auth: a)..slow = Completer();
      await startApp(tester, auth: a, profile: repo, settle: false);
      await tester.pump();
      expect(find.byKey(const Key('home-skeleton')), findsOneWidget);
      expect(find.byKey(const Key('home-slow')), findsNothing);
      await tester.pump(const Duration(seconds: 9));
      expect(find.byKey(const Key('home-slow')), findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-skeleton')), findsNothing);
      expect(find.text(AuthMessages.slowInternet), findsOneWidget);
      repo.slow = null;
      await tapText(tester, 'Try Again');
      expect(find.byKey(const Key('fitness-profile-card')), findsOneWidget);
      expect(find.text('Hey, Juan!'), findsOneWidget);
    });

    testWidgets('App start: the shapes come only when it takes long', (
      tester,
    ) async {
      await tester.pumpWidget(const StartingApp());
      expect(find.byKey(const Key('start-skeleton')), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('start-skeleton')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Account without answers: finish them, then calories show', (
      tester,
    ) async {
      final repo = await openHome(
        tester,
        profile: FakeProfileRepository.juan(answered: false),
      );
      expect(find.byKey(const Key('finish-profile')), findsOneWidget);
      expect(find.byKey(const Key('calories-card')), findsNothing);

      await tapText(tester, 'Start');
      expect(find.text('Physical Characteristics'), findsOneWidget);
      await tapKey(tester, const Key('sex-male'));
      await pickBirthdate(tester, '01/01/2000');
      await tester.enterText(find.byKey(const Key('height-cm')), '170');
      await tester.enterText(find.byKey(const Key('weight')), '70');
      await tester.pump();
      await tapText(tester, 'Next');
      await tapText(tester, 'Active');
      await tapText(tester, 'Next');
      await tapText(tester, 'Beginner');
      await tapText(tester, 'Bodyweight');
      await tapKey(tester, const Key('days-4'));
      await tapText(tester, 'Next');
      await tapKey(tester, const Key('pain-none'));
      await tapKey(tester, const Key('allergy-none'));
      await tapText(tester, 'Next');
      await tapText(tester, 'Fat Loss');
      await tapText(tester, 'Save My Profile');

      expect(repo.calls, contains('saveAllAnswers'));
      expect(repo.profile.onboardingCompleted, isTrue);
      expect(find.byKey(const Key('finish-profile')), findsNothing);
      expect(find.byKey(const Key('calories-card')), findsOneWidget);
    });

    testWidgets('"Set up your PIN" card still works', (tester) async {
      await openHome(tester);
      expect(find.byKey(const Key('pin-reminder')), findsOneWidget);
      await tapText(tester, 'Set Up PIN');
      expect(find.text('Create Account PIN'), findsOneWidget);
    });
  });

  group('Profile & Settings', () {
    testWidgets('Header and row summaries', (tester) async {
      await openHome(tester);
      await openProfile(tester);
      expect(textOf(tester, const Key('profile-full-name')), 'Juan Dela Cruz');
      expect(
        textOf(tester, const Key('profile-email')),
        FakeAuthRepository.email,
      );
      expect(find.text('Male • 25 yrs old • 170 cm • 70 kg'), findsOneWidget);
      expect(find.text('Active (1.55×)'), findsOneWidget);
      expect(
        find.text('Beginner • Bodyweight • 4 Days / Week'),
        findsOneWidget,
      );
      expect(find.text('No pain areas • No allergies'), findsOneWidget);
      expect(find.text('Fat Loss • 2,046 kcal/day'), findsOneWidget);
      expect(find.text('No PIN yet: set one up'), findsOneWidget);
    });

    testWidgets('Fitness Goals: change to General Fitness', (tester) async {
      final repo = await openHome(tester);
      await openProfile(tester);
      await tapKey(tester, const Key('row-goal'));
      expect(find.text('Fitness Goals'), findsOneWidget);
      await tapText(tester, 'General Fitness');
      await tapText(tester, 'Save Changes');
      expect(repo.profile.goal, 'general_fitness');
      expect(find.text('General Fitness • 2,546 kcal/day'), findsOneWidget);
    });

    testWidgets('Unsaved changes: Back asks; Keep Editing stays; Discard', (
      tester,
    ) async {
      final repo = await openHome(tester);
      await openProfile(tester);
      await tapKey(tester, const Key('row-activity'));
      await tapText(tester, 'Very active');
      await tapBack(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tapText(tester, 'Keep Editing');
      expect(find.text('Activity Level'), findsWidgets);
      await tapBack(tester);
      await tapText(tester, 'Discard');
      expect(repo.calls, isNot(contains('saveActivity')));
      expect(find.text('Active (1.55×)'), findsOneWidget);
    });

    testWidgets('No change: Back leaves without asking', (tester) async {
      await openHome(tester);
      await openProfile(tester);
      await tapKey(tester, const Key('row-activity'));
      await tapBack(tester);
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('Edit Profile Sections'), findsOneWidget);
    });

    testWidgets('Changing fitness level asks first', (tester) async {
      final repo = await openHome(tester);
      await openProfile(tester);
      await tapKey(tester, const Key('row-fitness'));
      await tapText(tester, 'Intermediate');
      await tapText(tester, 'Save Changes');
      expect(find.text('Change fitness level?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(repo.calls, isNot(contains('saveFitness')));

      await tapText(tester, 'Save Changes');
      await tapText(tester, 'Change Level');
      expect(repo.profile.fitnessLevel, 'intermediate');
    });

    testWidgets('Changing days per week asks first (program restarts at '
        'Day 1)', (tester) async {
      final repo = await openHome(tester);
      await openProfile(tester);
      await tapKey(tester, const Key('row-fitness'));
      await tapKey(tester, const Key('days-6'));
      await tapText(tester, 'Save Changes');
      expect(find.text('Change days per week?'), findsOneWidget);
      expect(find.textContaining('starts again at Day 1'), findsOneWidget);
      await tapText(tester, 'Change Days');
      expect(repo.profile.daysPerWeek, 6);
    });

    testWidgets('Changing only equipment does not warn', (tester) async {
      final repo = await openHome(tester);
      await openProfile(tester);
      await tapKey(tester, const Key('row-fitness'));
      await tapText(tester, 'Bodyweight + Dumbbells');
      await tapKey(tester, const Key('dumbbell-5'));
      await tapText(tester, 'Save Changes');
      expect(find.text('Change fitness level?'), findsNothing);
      expect(find.text('Change days per week?'), findsNothing);
      expect(repo.profile.equipment, 'dumbbells');
      expect(repo.profile.dumbbells, [5]);
    });

    testWidgets('Adjustable dumbbells: plates and pieces are saved', (
      tester,
    ) async {
      final repo = await openHome(tester);
      await openProfile(tester);
      await tapKey(tester, const Key('row-fitness'));
      await tapText(tester, 'Bodyweight + Dumbbells');
      await tapKey(tester, const Key('kind-adjustable'));
      await tapText(tester, 'Save Changes');
      // No plates yet: not saved.
      expect(find.text('Add the plates you own'), findsWidgets);
      await tapKey(tester, const Key('plate-2'));
      await tapKey(tester, const Key('plate-1.25'));
      expect(textOf(tester, const Key('plate-count-2')), '4 pieces');
      expect(
        textOf(tester, const Key('plates-two')),
        'Two dumbbells: 2.5 to 6.5 kg (3 weights)',
      );
      await tapKey(tester, const Key('plate-more-2'));
      expect(textOf(tester, const Key('plate-count-2')), '5 pieces');
      await tapText(tester, 'Save Changes');
      expect(repo.profile.equipment, 'dumbbells');
      expect(repo.profile.dumbbellKind, 'adjustable');
      expect(repo.profile.plates, const [Plate(2, 5), Plate(1.25, 4)]);
      expect(repo.profile.dumbbells, isEmpty);
      expect(repo.profile.dumbbellsLine, 'Adjustable: 2 kg × 5, 1.25 kg × 4');
    });

    testWidgets('Conditions: "None" grays out the others; saves', (
      tester,
    ) async {
      final repo = await openHome(tester);
      await openProfile(tester);
      await tapKey(tester, const Key('row-conditions'));
      // Saved with no pain areas -> "None" is ticked, the rest grayed out.
      await tapKey(tester, const Key('pain-knee'));
      expect(repo.profile.painAreas, isEmpty);
      await tapKey(tester, const Key('pain-none')); // turn None off
      await tapKey(tester, const Key('pain-knee'));
      await tapKey(tester, const Key('allergy-none')); // allergies on again
      await tapKey(tester, const Key('allergy-eggs'));
      await tapText(tester, 'Save Changes');
      expect(repo.profile.painAreas, {'knee'});
      expect(repo.profile.allergens, {'eggs'});
      expect(find.text('1 Pain area • 1 Allergy'), findsOneWidget);
    });

    testWidgets('Account & Personal Info: names and contact', (tester) async {
      final repo = await openHome(tester);
      await openProfile(tester);
      await tapKey(tester, const Key('row-account'));
      expect(find.text('0917-123-4567'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('contact')), '0812');
      await tapKey(tester, const Key('save-account'));
      expect(repo.calls, isNot(contains('saveAccount')));

      await tester.enterText(find.byKey(const Key('contact')), '09181112222');
      await tester.enterText(find.byKey(const Key('middle-name')), 'Santos');
      await tapKey(tester, const Key('save-account'));
      expect(repo.profile.contact, '09181112222');
      expect(
        textOf(tester, const Key('profile-full-name')),
        'Juan Santos Dela Cruz',
      );
    });

    testWidgets('Change Password: current checked, new must be Strong', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      await openHome(tester, auth: auth);
      await openProfile(tester);
      await tapKey(tester, const Key('row-account'));
      await tapKey(tester, const Key('change-password'));

      await type(tester, 'current-password', 'wrongPass1!');
      await type(tester, 'password', 'NewPass1!');
      await type(tester, 'confirm-password', 'NewPass1!');
      await tapKey(tester, const Key('save-password'));
      expect(find.text(AuthMessages.wrongCurrentPassword), findsOneWidget);

      await type(tester, 'current-password', FakeAuthRepository.password);
      await type(tester, 'password', 'weakpass');
      await type(tester, 'confirm-password', 'weakpass');
      await tapKey(tester, const Key('save-password'));
      expect(auth.changedPassword, isNull);

      await type(tester, 'password', 'NewPass1!');
      await type(tester, 'confirm-password', 'NewPass1!');
      await tapKey(tester, const Key('save-password'));
      expect(auth.changedPassword, 'NewPass1!');
      expect(find.text('Password changed.'), findsOneWidget);
    });

    testWidgets('Delete My Account: password, popup, then phone cleared', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      // This phone keeps a PIN, a workout in progress and sign-up answers.
      final pins = MemoryPinStore();
      final setUp = PinLock(
        store: pins,
        clock: FakeDeviceClock(),
        auth: auth,
        hasher: fastHasher,
      );
      await setUp.setPin('123456');
      final workouts = MemoryWorkoutStore()..data['user-juan'] = '{}';
      final drafts = MemoryDraftStore();
      var filesCleared = 0;
      await openHome(
        tester,
        auth: auth,
        pinStore: pins,
        workoutStore: workouts,
        draftStore: drafts,
        clearFiles: () async => filesCleared++,
      );
      for (final d in '123456'.split('')) {
        await tapText(tester, d);
      }
      workouts.data['user-juan'] = '{}';
      drafts.json = '{}';
      await openProfile(tester);
      await tapKey(tester, const Key('row-account'));
      await tapKey(tester, const Key('delete-account'));
      const button = Key('confirm-delete-account');

      // Nothing typed: no popup.
      await tapKey(tester, button);
      expect(find.text('Enter your password'), findsOneWidget);
      expect(find.text('Delete your account?'), findsNothing);

      // Cancel keeps the account.
      await type(tester, 'delete-password', 'wrongPass1!');
      await tapKey(tester, button);
      await tapText(tester, 'Cancel');
      expect(auth.deleted, isFalse);

      // Wrong password: nothing is deleted, on the phone either.
      await tapKey(tester, button);
      await tapKey(tester, const Key('confirm'));
      expect(find.text('Your password is wrong.'), findsOneWidget);
      expect(auth.isSignedIn, isTrue);
      expect(pins.data, isNotEmpty);
      expect(workouts.data, isNotEmpty);
      expect(drafts.json, isNotNull);
      expect(filesCleared, 0);

      // The server could not delete it: the message shows.
      auth.deleteFails = 'Your account was not deleted. Please try again.';
      await type(tester, 'delete-password', FakeAuthRepository.password);
      await tapKey(tester, button);
      await tapKey(tester, const Key('confirm'));
      expect(find.text(auth.deleteFails!), findsOneWidget);
      expect(auth.isSignedIn, isTrue);

      // Right password: Welcome, and the phone keeps nothing.
      auth.deleteFails = null;
      await tapKey(tester, button);
      await tapKey(tester, const Key('confirm'));
      expect(auth.deleted, isTrue);
      expect(auth.isSignedIn, isFalse);
      expect(find.text('Sign Up with Email'), findsOneWidget);
      expect(find.text('Your account has been deleted.'), findsOneWidget);
      expect(pins.data, isEmpty);
      expect(workouts.data, isEmpty);
      expect(drafts.json, isNull);
      expect(filesCleared, 1);
    });

    testWidgets('Change Email: taken and same refused; code changes it', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..signedIn = true;
      await openHome(tester, auth: auth);
      await openProfile(tester);
      await tapKey(tester, const Key('row-account'));
      await tapKey(tester, const Key('change-email'));

      await type(tester, 'new-email', FakeAuthRepository.email);
      await tapKey(tester, const Key('send-email-code'));
      expect(find.text('This is already your email.'), findsOneWidget);
      expect(auth.emailChangeCodesSent, 0);

      // A free address:
      await type(tester, 'new-email', 'juan.new@test.local');
      await tapKey(tester, const Key('send-email-code'));
      expect(auth.emailChangeCodesSent, 1);
      expect(find.text('Enter Email Code'), findsOneWidget);
      expect(find.textContaining('juan.new@test.local'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('code-field')), '000000');
      await tester.pumpAndSettle();
      expect(find.textContaining('wrong or has expired'), findsOneWidget);
      expect(auth.currentEmail, FakeAuthRepository.email);

      await tester.enterText(
        find.byKey(const Key('code-field')),
        FakeAuthRepository.goodCode,
      );
      await tester.pumpAndSettle();
      expect(auth.currentEmail, 'juan.new@test.local');
      expect(
        find.text('Email changed to juan.new@test.local.'),
        findsOneWidget,
      );
      expect(textOf(tester, const Key('account-email')), 'juan.new@test.local');
    });

    testWidgets('Change Email with secure change: both codes needed', (
      tester,
    ) async {
      final auth = FakeAuthRepository()
        ..signedIn = true
        ..secureEmailChange = true;
      await openHome(tester, auth: auth);
      await openProfile(tester);
      await tapKey(tester, const Key('row-account'));
      await tapKey(tester, const Key('change-email'));
      await type(tester, 'new-email', 'juan.new@test.local');
      await tapKey(tester, const Key('send-email-code'));
      await tester.enterText(
        find.byKey(const Key('code-field')),
        FakeAuthRepository.goodCode,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('your current email'), findsOneWidget);
      expect(auth.currentEmail, FakeAuthRepository.email);

      await tester.enterText(
        find.byKey(const Key('code-field')),
        FakeAuthRepository.oldEmailCode,
      );
      await tester.pumpAndSettle();
      expect(auth.currentEmail, 'juan.new@test.local');
    });

    testWidgets('Secure change: the current address code may come first', (
      tester,
    ) async {
      final auth = FakeAuthRepository()
        ..signedIn = true
        ..secureEmailChange = true;
      await openHome(tester, auth: auth);
      await openProfile(tester);
      await tapKey(tester, const Key('row-account'));
      await tapKey(tester, const Key('change-email'));
      await type(tester, 'new-email', 'juan.new@test.local');
      await tapKey(tester, const Key('send-email-code'));
      // The current address's code typed first (found on the emulator).
      await tester.enterText(
        find.byKey(const Key('code-field')),
        FakeAuthRepository.oldEmailCode,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('wrong or has expired'), findsNothing);
      expect(
        find.textContaining('type the code we sent to your new email'),
        findsOneWidget,
      );
      expect(auth.currentEmail, FakeAuthRepository.email);

      await tester.enterText(
        find.byKey(const Key('code-field')),
        FakeAuthRepository.goodCode,
      );
      await tester.pumpAndSettle();
      expect(auth.currentEmail, 'juan.new@test.local');
    });

    testWidgets('Email already used by another account is refused', (
      tester,
    ) async {
      // The fake says only Juan's address is taken; sign in as someone else.
      final auth = FakeAuthRepository()
        ..signedIn = true
        ..signedInEmail = 'maria@test.local';
      await openHome(tester, auth: auth);
      await openProfile(tester);
      await tapKey(tester, const Key('row-account'));
      await tapKey(tester, const Key('change-email'));
      await type(tester, 'new-email', FakeAuthRepository.email);
      await tapKey(tester, const Key('send-email-code'));
      expect(find.text(AuthMessages.emailTakenForChange), findsOneWidget);
      expect(auth.emailChangeCodesSent, 0);
    });

    testWidgets('Photo: gallery upload shows it; remove -> initials', (
      tester,
    ) async {
      ImageSource? asked;
      final repo = await openHome(
        tester,
        photoPicker: (source) async {
          asked = source;
          return XFile.fromData(tinyPng, name: 'me.png', path: 'me.png');
        },
      );
      await openProfile(tester);
      await tapKey(tester, const Key('change-photo'));
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Remove photo'), findsNothing);
      await tapText(tester, 'Choose from gallery');
      expect(asked, ImageSource.gallery);
      expect(repo.profile.photoPath, 'user-juan/photo-1.png');
      expect(find.byKey(const Key('avatar-photo')), findsOneWidget);

      await tapKey(tester, const Key('change-photo'));
      await tapText(tester, 'Take a photo');
      expect(asked, ImageSource.camera);
      expect(repo.files.keys, ['user-juan/photo-2.png']); // old one removed

      await tapKey(tester, const Key('change-photo'));
      await tapText(tester, 'Remove photo');
      await tapText(tester, 'Remove');
      expect(repo.profile.photoPath, isNull);
      expect(repo.files, isEmpty);
      expect(find.byKey(const Key('avatar-photo')), findsNothing);
      expect(find.text('JD'), findsOneWidget);
    });

    testWidgets('Photo of a wrong type is refused', (tester) async {
      final repo = await openHome(
        tester,
        photoPicker: (_) async =>
            XFile.fromData(tinyPng, name: 'me.heic', path: 'me.heic'),
      );
      await openProfile(tester);
      await tapKey(tester, const Key('change-photo'));
      await tapText(tester, 'Choose from gallery');
      expect(find.text('Use a JPG, PNG or WEBP photo.'), findsOneWidget);
      expect(repo.calls, isNot(contains('uploadPhoto')));
    });

    testWidgets('Security & PIN: set up, then change it', (tester) async {
      final store = MemoryPinStore();
      await openHome(tester, pinStore: store);
      await openProfile(tester);
      await tapKey(tester, const Key('row-security'));
      expect(textOf(tester, const Key('pin-status')), 'No PIN yet');
      await tapKey(tester, const Key('set-up-pin'));
      await pressPin(tester, '246810');
      await pressPin(tester, '246810');
      await tapText(tester, 'Confirm PIN');
      expect(textOf(tester, const Key('pin-status')), 'Your PIN is set');

      await tapKey(tester, const Key('change-pin'));
      await pressPin(tester, '111111');
      expect(find.text('Wrong PIN. Try again.'), findsOneWidget);
      await pressPin(tester, '246810');
      expect(find.text('Choose a New PIN'), findsOneWidget);
      await pressPin(tester, '135799');
      await pressPin(tester, '135799');
      await tapText(tester, 'Confirm PIN');
      expect(find.text('PIN changed.'), findsOneWidget);
      expect(textOf(tester, const Key('pin-status')), 'Your PIN is set');

      // The new PIN works, the old one does not.
      final lock = PinLock(
        store: store,
        clock: FakeDeviceClock(),
        auth: FakeAuthRepository()..signedIn = true,
        hasher: fastHasher,
      );
      await lock.load();
      expect(await lock.enter('246810'), isA<PinWrong>());
      expect(await lock.enter('135799'), isA<PinRight>());
    });

    testWidgets('Account without answers: sections open the question steps', (
      tester,
    ) async {
      await openHome(
        tester,
        profile: FakeProfileRepository.juan(answered: false),
      );
      await openProfile(tester);
      expect(find.text('Not answered yet'), findsNWidgets(5));
      await tapKey(tester, const Key('row-goal'));
      expect(find.text('Physical Characteristics'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
    });

    testWidgets('Signing out forgets the profile', (tester) async {
      final auth = FakeAuthRepository()..signedIn = true;
      await openHome(tester, auth: auth);
      await openProfile(tester);
      await tapKey(tester, const Key('log-out'));
      await tapKey(tester, const Key('confirm'));
      expect(find.text('Sign Up with Email'), findsOneWidget);
    });
  });

  group('Profile answers', () {
    test('toDraft fills the edit boxes; saved "no pain" means None', () {
      final d = FakeProfileRepository.juan().toDraft();
      expect(d.heightCmText, '170');
      expect(d.weightText, '70');
      expect(d.noPain, isTrue);
      expect(d.noAllergies, isTrue);
      expect(d.contact, '0917-123-4567');
      for (var s = 2; s <= 6; s++) {
        expect(d.problemOn(s, PhDate.today()), isNull, reason: 'step $s');
      }
    });

    test('An account without answers starts with nothing chosen', () {
      final d = FakeProfileRepository.juan(answered: false).toDraft();
      expect(d.noPain, isFalse);
      expect(d.noAllergies, isFalse);
      expect(d.problemOn(2, PhDate.today()), isNotNull);
    });

    test('Typed allergies and foods to avoid are kept', () {
      final p = UserProfile(
        id: 'x',
        email: 'x@test.local',
        onboardingCompleted: true,
        allergens: const {'eggs'},
        otherAllergies: [
          OtherAllergy('Sesame', const [FoodChoice(id: 1, name: 'Sesame oil')]),
        ],
      );
      final d = p.toDraft();
      expect(d.othersOn, isTrue);
      expect(d.noAllergies, isFalse);
      expect(d.otherAllergies.single.foods.single.id, 1);
      expect(p.conditionsLine, 'No pain areas • 2 Allergies');
    });
  });
}

Future<void> pressPin(WidgetTester tester, String digits) async {
  for (final d in digits.split('')) {
    final key = find.byKey(Key('pin-key-$d'));
    await tester.ensureVisible(key);
    await tester.tap(key);
    await tester.pump();
  }
  await tester.pumpAndSettle();
}
