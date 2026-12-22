import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The Dashboard's numbers: only totals, nothing about one person.
class DashboardTotals {
  const DashboardTotals({
    required this.users,
    required this.male,
    required this.female,
    required this.sexUnknown,
    required this.age18to25,
    required this.age26up,
    required this.ageUnknown,
    required this.mealsLogged,
    required this.exercises,
    required this.routines,
    required this.foods,
    required this.dishes,
    required this.notes,
  });

  /// Normal accounts, the same ones as the Users page (no admins).
  final int users;
  final int male;
  final int female;

  /// No answer yet (the fitness profile is not finished).
  final int sexUnknown;
  final int age18to25;
  final int age26up;
  final int ageUnknown;

  /// Every food or dish ever logged; never goes down.
  final int mealsLogged;
  final int exercises;
  final int routines;
  final int foods;
  final int dishes;
  final int notes;
}

/// The server calls of the Dashboard. Tests use a pretend version.
abstract class AdminDashboardRepository {
  Future<DashboardTotals> totals();
}

final adminDashboardRepositoryProvider = Provider<AdminDashboardRepository>(
  (ref) => throw UnimplementedError('Set adminDashboardRepositoryProvider'),
);
