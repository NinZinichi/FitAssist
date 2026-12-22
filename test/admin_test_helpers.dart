import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/admin/admin_app.dart';
import 'package:fitassist/admin/dashboard/admin_dashboard_repository.dart';
import 'package:fitassist/admin/dishes/admin_dishes_repository.dart';
import 'package:fitassist/admin/documents/admin_notes_repository.dart';
import 'package:fitassist/admin/foods/admin_foods_repository.dart';
import 'package:fitassist/admin/profile/admin_profile_repository.dart';
import 'package:fitassist/admin/users/admin_users_repository.dart';
import 'package:fitassist/admin/workouts/admin_workouts_repository.dart';
import 'package:fitassist/admin/workouts/exercise_picture.dart';
import 'package:fitassist/features/auth/data/auth_providers.dart';
import 'package:fitassist/features/auth/domain/pin_lock.dart';

import 'fake_admin_dashboard.dart';
import 'fake_admin_dishes.dart';
import 'fake_admin_foods.dart';
import 'fake_admin_notes.dart';
import 'fake_admin_profile.dart';
import 'fake_admin_users.dart';
import 'fake_admin_workouts.dart';
import 'fake_auth_repository.dart';
import 'fake_pin.dart';

/// Everything one pretend browser has.
class Browser {
  /// The file "picked" from the computer; null = cancelled.
  Uint8List? pickedPicture;

  final auth = FakeAuthRepository()
    ..webAdmin = true
    ..isAdmin = true;
  final store = MemoryPinStore();
  final clock = FakeDeviceClock();
  DateTime time = DateTime(2026, 12, 21, 9);
  bool checkWorks = true;
  final dashboard = FakeAdminDashboard();
  final profile = FakeAdminProfile();
  final users = FakeAdminUsers();
  final foods = FakeAdminFoods();
  final dishes = FakeAdminDishes();
  final workouts = FakeAdminWorkouts();
  final notes = FakeAdminNotes();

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
          adminDashboardRepositoryProvider.overrideWithValue(dashboard),
          adminProfileRepositoryProvider.overrideWithValue(profile),
          adminUsersRepositoryProvider.overrideWithValue(users),
          adminFoodsRepositoryProvider.overrideWithValue(foods),
          adminDishesRepositoryProvider.overrideWithValue(dishes),
          adminWorkoutsRepositoryProvider.overrideWithValue(workouts),
          adminNotesRepositoryProvider.overrideWithValue(notes),
          pictureFileProvider.overrideWithValue(() async {
            final p = pickedPicture;
            return p == null ? null : XFile.fromData(p, name: 'test.gif');
          }),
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
  expect(find.text('Meals logged'), findsOneWidget);
  return b;
}
