import 'package:fitassist/admin/dashboard/admin_dashboard_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

/// Pretend totals for the Dashboard: no server.
class FakeAdminDashboard implements AdminDashboardRepository {
  int users = 7;
  int noAnswer = 0;
  int meals = 1234;

  /// Set to make every call fail.
  AuthFailure? failure;
  int calls = 0;

  @override
  Future<DashboardTotals> totals() async {
    calls++;
    if (failure != null) throw failure!;
    return DashboardTotals(
      users: users,
      male: 4,
      female: 3,
      sexUnknown: noAnswer,
      age18to25: 5,
      age26up: 2,
      ageUnknown: noAnswer,
      mealsLogged: meals,
      exercises: 54,
      routines: 1,
      foods: 1542,
      dishes: 8,
      notes: 22,
    );
  }
}
