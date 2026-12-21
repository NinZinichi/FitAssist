import 'dart:typed_data';

import 'package:fitassist/admin/users/admin_users_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/onboarding/domain/sign_up_draft.dart';
import 'package:fitassist/features/profile/domain/user_profile.dart';

/// Pretend accounts for the Users page: no server. The admin's password is
/// [password].
class FakeAdminUsers implements AdminUsersRepository {
  static const password = 'abcdeF1!';

  final accounts = <AccountRow>[
    // The signed-in admin (FakeAuthRepository.userId).
    row('user-juan', 'Juan', 'Admin', role: AccountRole.admin),
    row('admin-2', 'Bea', 'Second', role: AccountRole.admin),
    AccountRow(
      id: 'u-maria',
      email: 'maria@test.local',
      role: AccountRole.user,
      joinedOn: DateTime.utc(2026, 12, 18),
      emailConfirmed: true,
      firstName: 'Maria',
      lastName: 'Santos',
      sex: 'female',
      age: 24,
      goal: 'fat_loss',
      level: 'beginner',
    ),
    AccountRow(
      id: 'u-new',
      email: 'new@test.local',
      role: AccountRole.user,
      joinedOn: DateTime.utc(2026, 12, 20),
      emailConfirmed: false,
      firstName: 'Nico',
      lastName: 'Unfinished',
    ),
  ];

  static AccountRow row(
    String id,
    String first,
    String last, {
    AccountRole role = AccountRole.user,
  }) => AccountRow(
    id: id,
    email: '$id@test.local',
    role: role,
    joinedOn: DateTime.utc(2026, 12, 1),
    emailConfirmed: true,
    firstName: first,
    lastName: last,
  );

  /// Set to make every call fail.
  AuthFailure? failure;

  /// What the page asked for, last.
  UsersQuery? lastQuery;
  int actions = 0;

  @override
  Future<AccountPage> list(UsersQuery q) async {
    lastQuery = q;
    if (failure != null) throw failure!;
    final all = [
      for (final a in accounts)
        if (a.role == q.role &&
            '${a.fullName} ${a.email}'.toLowerCase().contains(
              q.search.trim().toLowerCase(),
            ) &&
            (q.sex == null || a.sex == q.sex) &&
            (q.goal == null || a.goal == q.goal) &&
            (q.level == null || a.level == q.level))
          a,
    ];
    return AccountPage(
      all.skip(q.page * q.pageSize).take(q.pageSize).toList(),
      all.length,
    );
  }

  @override
  Future<AccountDetails?> details(String id) async {
    if (failure != null) throw failure!;
    final a = accounts.where((a) => a.id == id).firstOrNull;
    if (a == null) return null;
    final known = id == 'u-maria';
    return AccountDetails(
      row: a,
      today: DateTime.utc(2026, 12, 21),
      profile: known
          ? UserProfile(
              id: id,
              email: a.email,
              firstName: 'Maria',
              lastName: 'Santos',
              contact: '09171234567',
              sex: 'female',
              birthdate: DateTime.utc(2002, 5, 1),
              heightCm: 160,
              weightKg: 60,
              activityFactor: 1.55,
              fitnessLevel: 'beginner',
              equipment: 'bodyweight',
              daysPerWeek: 4,
              goal: 'fat_loss',
              painAreas: const {'knee'},
              otherAllergies: [
                OtherAllergy('Sesame', [
                  const FoodChoice(id: 1, name: 'Sesame seeds'),
                ]),
              ],
              onboardingCompleted: true,
            )
          : UserProfile(id: id, email: a.email),
      target: known
          ? const DailyTarget(
              calories: 1546.4,
              proteinG: 96,
              fatG: 43,
              carbsG: 194,
              goal: 'fat_loss',
            )
          : null,
    );
  }

  @override
  Future<Uint8List> photo(String path) async =>
      throw const AuthFailure(AuthMessages.somethingWrong);

  void _check(String typed) {
    actions++;
    if (failure != null) throw failure!;
    if (typed != password) throw const AuthFailure('Your password is wrong.');
  }

  @override
  Future<String> addAdmin({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
  }) async {
    _check(password);
    if (accounts.any((a) => a.email == email.trim())) {
      throw const AuthFailure(
        'This email already has a FitAssist account. Use another email.',
      );
    }
    accounts.add(
      AccountRow(
        id: 'made',
        email: email.trim(),
        role: AccountRole.admin,
        joinedOn: DateTime.utc(2026, 12, 21),
        emailConfirmed: true,
        waitingForPassword: true,
        firstName: firstName.trim(),
        lastName: lastName.trim(),
      ),
    );
    return 'starter1!';
  }

  @override
  Future<void> deleteUser({
    required String id,
    required String email,
    required String password,
  }) async {
    _check(password);
    accounts.removeWhere((a) => a.id == id);
  }
}
