import 'package:supabase_flutter/supabase_flutter.dart';

import '../shell/admin_calls.dart';
import 'admin_dashboard_repository.dart';

/// The real server call: one database function that answers only admins,
/// with totals only (migration 20261224090000_admin_dashboard.sql).
class SupabaseAdminDashboardRepository implements AdminDashboardRepository {
  SupabaseAdminDashboardRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<DashboardTotals> totals() => adminCall(() async {
    final rows = await _client.rpc<List<dynamic>>('admin_dashboard');
    final r = (rows.single as Map).cast<String, dynamic>();
    int n(String column) => (r[column] as num).toInt();
    return DashboardTotals(
      users: n('users'),
      male: n('male'),
      female: n('female'),
      sexUnknown: n('sex_unknown'),
      age18to25: n('age_18_25'),
      age26up: n('age_26_up'),
      ageUnknown: n('age_unknown'),
      mealsLogged: n('meals_logged'),
      exercises: n('exercises'),
      routines: n('routines'),
      foods: n('foods'),
      dishes: n('dishes'),
      notes: n('notes'),
    );
  });
}
