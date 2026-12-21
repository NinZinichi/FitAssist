import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/utils/ph_date.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/profile/data/supabase_profile_repository.dart';
import '../../features/profile/domain/user_profile.dart';
import 'admin_users_repository.dart';

/// The real server calls. The list and details come straight from the
/// database, which answers only admins; adding, changing and deleting go
/// through the Edge Function admin-users, which checks the password.
class SupabaseAdminUsersRepository implements AdminUsersRepository {
  SupabaseAdminUsersRepository(this._client);

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> _rows(Map<String, dynamic> params) async {
    final rows = await _client.rpc<List<dynamic>>(
      'admin_list_users',
      params: params,
    );
    return [for (final r in rows) (r as Map).cast<String, dynamic>()];
  }

  static AccountRow _row(Map<String, dynamic> r) => AccountRow(
    id: r['id'] as String,
    email: r['email'] as String? ?? '',
    role: AccountRole.of(r['role']),
    joinedOn: PhDate.fromDb(r['joined_on'] as String),
    emailConfirmed: r['email_confirmed'] == true,
    waitingForPassword: r['must_change_password'] == true,
    firstName: r['first_name'] as String? ?? '',
    middleName: r['middle_name'] as String? ?? '',
    lastName: r['last_name'] as String? ?? '',
    photoPath: r['photo_path'] as String?,
    sex: r['sex'] as String?,
    age: (r['age'] as num?)?.toInt(),
    goal: r['goal'] as String?,
    level: r['fitness_level'] as String?,
  );

  @override
  Future<AccountPage> list(UsersQuery q) => _run(() async {
    // Admins have no answers, so those filters are not shown for them.
    final users = q.role == AccountRole.user;
    final rows = await _rows({
      'p_role': q.role.code,
      'p_search': q.search,
      'p_sex': users ? q.sex : null,
      'p_age': users ? q.age : null,
      'p_goal': users ? q.goal : null,
      'p_level': users ? q.level : null,
      'p_limit': q.pageSize,
      'p_offset': q.page * q.pageSize,
    });
    return AccountPage([
      for (final r in rows) _row(r),
    ], rows.isEmpty ? 0 : (rows.first['total'] as num).toInt());
  });

  @override
  Future<AccountDetails?> details(String id) => _run(() async {
    final rows = await _rows({'p_id': id});
    if (rows.isEmpty) return null;
    final today = PhDate.today();
    final profile = await SupabaseProfileRepository.readProfile(_client, id);
    final t = await _client
        .from('daily_targets')
        .select('calories, protein_g, fat_g, carbs_g, goal')
        .eq('user_id', id)
        .eq('target_date', PhDate.toDb(today))
        .maybeSingle();
    return AccountDetails(
      row: _row(rows.first),
      profile: profile,
      today: today,
      target: t == null
          ? null
          : DailyTarget(
              calories: (t['calories'] as num).toDouble(),
              proteinG: (t['protein_g'] as num).toDouble(),
              fatG: (t['fat_g'] as num).toDouble(),
              carbsG: (t['carbs_g'] as num).toDouble(),
              goal: t['goal'] as String,
            ),
    );
  });

  @override
  Future<Uint8List> photo(String path) => _run(
    () => _client.storage.from(SupabaseProfileRepository.bucket).download(path),
  );

  @override
  Future<String> addAdmin({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
  }) async {
    final answer = await _ask({
      'action': 'add_admin',
      'first_name': firstName.trim(),
      'last_name': lastName.trim(),
      'email': email.trim(),
      'password': password,
    });
    return answer is Map ? answer['default_password'] as String? ?? '' : '';
  }

  @override
  Future<void> deleteUser({
    required String id,
    required String email,
    required String password,
  }) => _ask({
    'action': 'delete_user',
    'user_id': id,
    'email': email.trim(),
    'password': password,
  });

  Future<dynamic> _ask(Map<String, dynamic> body) => _run(() async {
    try {
      final response = await _client.functions
          .invoke('admin-users', body: body)
          .timeout(const Duration(seconds: 45));
      return response.data;
    } on TimeoutException {
      throw const AuthFailure(
        'The server took too long to answer. '
        'Check the list first, then try again if needed.',
      );
    } on FunctionException catch (e) {
      // Status 0 = the request never reached the server.
      if (e.status == 0) throw const AuthFailure(AuthMessages.noInternet);
      final d = e.details;
      final message = d is Map && d['message'] is String
          ? d['message'] as String
          : AuthMessages.somethingWrong;
      if (d is Map &&
          (d['error'] == 'not_admin' || d['error'] == 'signed_out')) {
        throw AdminAccessLost(message);
      }
      throw AuthFailure(message);
    }
  });

  Future<T> _run<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AuthFailure {
      rethrow;
    } on PostgrestException catch (e) {
      if (e.code == '42501') {
        throw const AdminAccessLost('This account is not an admin any more.');
      }
      throw const AuthFailure(AuthMessages.somethingWrong);
    } catch (e) {
      final text = e.toString().toLowerCase();
      if (text.contains('socket') ||
          text.contains('clientexception') ||
          text.contains('failed host lookup') ||
          text.contains('failed to fetch')) {
        throw const AuthFailure(AuthMessages.noInternet);
      }
      throw const AuthFailure(AuthMessages.somethingWrong);
    }
  }
}
