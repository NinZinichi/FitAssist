import '../../nutrition/domain/nutrition_models.dart';
import '../../nutrition/domain/nutrition_repository.dart';
import '../../nutrition/domain/nutrition_rules.dart';
import '../../profile/domain/user_profile.dart';
import '../../workout/domain/workout_models.dart';
import '../../workout/domain/workout_repository.dart';

/// What a report shows (SPEC section 7, Allen 2026-12-20), for the days
/// [from] to [to]: already cut to the sign-up day and to today.
/// Only real saved numbers: workout logs and food logs (foods and dishes)
/// with their snapshots, and the daily targets saved for those days.
/// Lists are newest first (Allen, 2026-12-20).
class ReportData {
  const ReportData({
    required this.from,
    required this.to,
    required this.workouts,
    required this.days,
    this.targets = const {},
  });

  final DateTime from;
  final DateTime to;

  /// Workouts in the period, newest first.
  final List<WorkoutLog> workouts;

  /// Every day of the period (from [from] to [to]), newest first, with the
  /// food totals of that day (0 and no logs when nothing was logged).
  final List<DayTotal> days;

  /// The daily targets saved for these days (a day the app wasn't opened
  /// has none).
  final Map<DateTime, DailyTarget> targets;

  bool get hasWorkouts => workouts.isNotEmpty;
  bool get hasFood => loggedDays > 0;

  int get workoutCount => workouts.length;

  /// Formula 7 results added up (worked out by the database per workout).
  double get kcalBurned => workouts.fold(0.0, (s, l) => s + l.caloriesBurned);

  /// Whole minutes of real time spent, like Home's Workout Overview.
  int get minutes =>
      workouts.fold<int>(0, (s, l) => s + l.duration.inSeconds) ~/ 60;

  List<DayTotal> get _logged => [
    for (final d in days)
      if (d.hasLogs) d,
  ];

  /// Days with food logged.
  int get loggedDays => _logged.length;

  double get intakeKcal => days.fold(0.0, (s, d) => s + d.kcal);

  /// Averages over the days with food logged (Allen, 2026-12-20: empty days
  /// don't pull them down). 0 when nothing was logged.
  double _avg(double Function(DayTotal d) value) {
    final logged = _logged;
    if (logged.isEmpty) return 0;
    return logged.fold(0.0, (s, d) => s + value(d)) / logged.length;
  }

  double get avgKcal => _avg((d) => d.kcal);
  double get avgProteinG => _avg((d) => d.proteinG);
  double get avgCarbsG => _avg((d) => d.carbsG);
  double get avgFatG => _avg((d) => d.fatG);

  DailyTarget? targetOn(DateTime day) => targets[NutritionRules.dayOnly(day)];
}

abstract final class ReportRules {
  /// The PDF covers the last 7 or 30 days, ending today (Allen, 2026-12-20).
  static const pdfDays = [7, 30];

  /// [from] to [to], but never before [firstDay] (sign-up day) and never
  /// after [today]. Null when nothing is left.
  static (DateTime, DateTime)? clip(
    DateTime from,
    DateTime to,
    DateTime today,
    DateTime? firstDay,
  ) {
    var f = NutritionRules.dayOnly(from);
    var t = NutritionRules.dayOnly(to);
    if (firstDay != null && f.isBefore(firstDay)) f = firstDay;
    if (t.isAfter(today)) t = today;
    if (f.isAfter(t)) return null;
    return (f, t);
  }

  /// The last [days] days, today included.
  static (DateTime, DateTime) lastDays(int days, DateTime today) =>
      (DateTime.utc(today.year, today.month, today.day - (days - 1)), today);

  static ReportData build({
    required DateTime from,
    required DateTime to,
    required List<WorkoutLog> workouts,
    required List<FoodLog> foodLogs,
    Map<DateTime, DailyTarget> targets = const {},
  }) {
    bool inside(DateTime d) => !d.isBefore(from) && !d.isAfter(to);
    final w = [
      for (final l in workouts)
        if (inside(NutritionRules.dayOnly(l.date))) l,
    ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final food = [
      for (final l in foodLogs)
        if (inside(l.date)) l,
    ];
    return ReportData(
      from: from,
      to: to,
      workouts: w,
      days: NutritionRules.dayTotals(food, from, to).reversed.toList(),
      targets: {
        for (final e in targets.entries)
          if (inside(e.key)) e.key: e.value,
      },
    );
  }

  /// An empty report (the period is all before sign-up or after today).
  static ReportData empty(DateTime from, DateTime to) =>
      ReportData(from: from, to: to, workouts: const [], days: const []);
}

/// Loads a report's data from the server.
class ReportLoader {
  const ReportLoader({required this.food, required this.workouts});

  final NutritionRepository food;
  final WorkoutRepository workouts;

  /// [from] to [to] cut to the sign-up day ([firstDay]) and [today].
  Future<ReportData> load({
    required DateTime from,
    required DateTime to,
    required DateTime today,
    required DateTime? firstDay,
  }) async {
    final first = firstDay ?? await food.firstLogDay();
    final range = ReportRules.clip(from, to, today, first);
    if (range == null) return ReportRules.empty(from, to);
    final (f, t) = range;
    final results = await Future.wait([
      workouts.logsBetween(f, t),
      food.logsBetween(f, t),
      food.targetsBetween(f, t),
    ]);
    return ReportRules.build(
      from: f,
      to: t,
      workouts: results[0] as List<WorkoutLog>,
      foodLogs: results[1] as List<FoodLog>,
      targets: results[2] as Map<DateTime, DailyTarget>,
    );
  }
}
