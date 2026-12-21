import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/domain/auth_repository.dart';
import '../../features/profile/domain/user_profile.dart';

/// Which kind of account the Users page lists.
enum AccountRole {
  user('client'),
  admin('admin');

  const AccountRole(this.code);

  /// As saved in the database.
  final String code;

  static AccountRole of(Object? code) => code == 'admin' ? admin : user;
}

/// One line of the Users page.
class AccountRow {
  const AccountRow({
    required this.id,
    required this.email,
    required this.role,
    required this.joinedOn,
    required this.emailConfirmed,
    this.waitingForPassword = false,
    this.firstName = '',
    this.middleName = '',
    this.lastName = '',
    this.photoPath,
    this.sex,
    this.age,
    this.goal,
    this.level,
  });

  final String id;
  final String email;
  final AccountRole role;

  /// Philippine date.
  final DateTime joinedOn;
  final bool emailConfirmed;

  /// A new admin who has not replaced the default password yet.
  final bool waitingForPassword;
  final String firstName;
  final String middleName;
  final String lastName;
  final String? photoPath;
  final String? sex;
  final int? age;
  final String? goal;
  final String? level;

  UserProfile get _names => UserProfile(
    id: id,
    email: email,
    firstName: firstName,
    middleName: middleName,
    lastName: lastName,
  );

  String get fullName => _names.fullName;
  String get initials => _names.initials;
}

/// What the list shows: search, filters and page.
@immutable
class UsersQuery {
  const UsersQuery({
    this.role = AccountRole.user,
    this.search = '',
    this.sex,
    this.age,
    this.goal,
    this.level,
    this.pageSize = 10,
    this.page = 0,
  });

  static const pageSizes = [10, 25, 50];
  static const ageGroups = ['18-25', '26+'];

  final AccountRole role;
  final String search;
  final String? sex;

  /// One of [ageGroups]; null = every age.
  final String? age;
  final String? goal;
  final String? level;
  final int pageSize;

  /// 0 = the first page.
  final int page;

  bool get hasFilters =>
      search.trim().isNotEmpty ||
      sex != null ||
      age != null ||
      goal != null ||
      level != null;

  /// The same list on another page.
  UsersQuery onPage(int page) => UsersQuery(
    role: role,
    search: search,
    sex: sex,
    age: age,
    goal: goal,
    level: level,
    pageSize: pageSize,
    page: page,
  );

  /// A change of search, filter or page size: back to the first page.
  UsersQuery change({
    String? search,
    int? pageSize,
    ValueGetter<String?>? sex,
    ValueGetter<String?>? age,
    ValueGetter<String?>? goal,
    ValueGetter<String?>? level,
  }) => UsersQuery(
    role: role,
    search: search ?? this.search,
    sex: sex == null ? this.sex : sex(),
    age: age == null ? this.age : age(),
    goal: goal == null ? this.goal : goal(),
    level: level == null ? this.level : level(),
    pageSize: pageSize ?? this.pageSize,
  );
}

/// One page of the list, and how many accounts match in all.
class AccountPage {
  const AccountPage(this.rows, this.total);
  final List<AccountRow> rows;
  final int total;
}

/// Everything the user's page shows.
class AccountDetails {
  const AccountDetails({
    required this.row,
    required this.profile,
    required this.today,
    this.target,
  });

  final AccountRow row;
  final UserProfile profile;

  /// Today in the Philippines.
  final DateTime today;

  /// Null when the user has not opened the app today.
  final DailyTarget? target;
}

/// The signed-in account may not use the Web Admin any more (signed out, or
/// another admin deleted it).
class AdminAccessLost extends AuthFailure {
  const AdminAccessLost(super.message);
}

/// The Users page's server calls. Every method throws an [AuthFailure] with
/// plain words when it fails.
abstract class AdminUsersRepository {
  Future<AccountPage> list(UsersQuery query);

  /// Null when the account no longer exists.
  Future<AccountDetails?> details(String id);

  Future<Uint8List> photo(String path);

  /// Makes a new admin account and returns its default password, which the
  /// new admin must replace at the first login. [password] is always the
  /// signed-in admin's own.
  Future<String> addAdmin({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
  });

  /// Deletes an account with everything in it. [email] is what the admin
  /// typed to confirm a normal user; empty for another admin.
  Future<void> deleteUser({
    required String id,
    required String email,
    required String password,
  });
}

/// admin_app.dart gives the real one; tests give a pretend one.
final adminUsersRepositoryProvider = Provider<AdminUsersRepository>(
  (ref) => throw UnimplementedError('Set adminUsersRepositoryProvider'),
);

/// The list's search, filters and page, kept while a user's page is open.
final usersQueryProvider = NotifierProvider<UsersQueryNotifier, UsersQuery>(
  UsersQueryNotifier.new,
);

class UsersQueryNotifier extends Notifier<UsersQuery> {
  @override
  UsersQuery build() => const UsersQuery();

  void set(UsersQuery query) => state = query;
}

/// A profile photo; null (initials) when it cannot be loaded.
final accountPhotoProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>((ref, path) async {
      try {
        return await ref.watch(adminUsersRepositoryProvider).photo(path);
      } on AuthFailure {
        return null;
      }
    });
