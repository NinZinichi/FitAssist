import 'workout_models.dart';

/// What today's plan card shows.
enum PlanState {
  /// The fitness profile is not filled in yet.
  needsProfile,

  /// No routine or schedule found for the user's level and equipment.
  noRoutine,

  /// A workout was started and not finished (kept on the phone).
  inProgress,

  /// Today's workout is done (one per day).
  doneToday,

  /// Today is a rest day in the program.
  restDay,

  /// Today's routine can be started.
  ready,
}

class TodayPlan {
  const TodayPlan({
    required this.state,
    this.todayRoutine,
    this.todayStep,
    this.todayNumber,
    this.upcoming,
    this.upcomingNumber,
    this.routineCount = 0,
    this.todayLog,
    this.doneThisWeek = 0,
    this.daysPerWeek,
  });

  final PlanState state;

  /// Today's planned routine (null on a rest day).
  final Routine? todayRoutine;

  /// Today's program day (1-7) when today is a workout day.
  final int? todayStep;

  /// Today's workout-day number ("Day 2" of days per week).
  final int? todayNumber;

  /// The next workout day after today, its routine and program day.
  final UpcomingWorkout? upcoming;

  /// Workout-day number of [upcoming] ("Day 2"), or null.
  final int? upcomingNumber;
  final int routineCount;
  final WorkoutLog? todayLog;
  final int doneThisWeek;
  final int? daysPerWeek;

  /// The routine "up next": today's, else the next training day's.
  Routine? get next => todayRoutine ?? upcoming?.routine;
}

/// This week's totals for the "Workout Overview" card.
class WeekOverview {
  const WeekOverview({
    required this.workouts,
    required this.calories,
    required this.minutes,
  });

  final int workouts;
  final double calories;

  /// Whole minutes of real time spent.
  final int minutes;
}

/// The workout rules (SPEC section 4, decisions 2026-12-18).
abstract final class WorkoutRules {
  /// Rest timer between sets.
  static const rest = Duration(seconds: 30);

  /// "+10 s" on the rest timer.
  static const restExtra = Duration(seconds: 10);

  /// Reps can be set from 1 (no skipping) up to this.
  static const maxReps = 300;

  /// The week's Sunday (weeks run Sunday to Saturday, Allen 2026-12-19).
  /// [day] is a Philippine calendar day.
  static DateTime weekStart(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day - day.weekday % 7);

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Logs from [from] to [to], both days included.
  static List<WorkoutLog> between(
    List<WorkoutLog> logs,
    DateTime from,
    DateTime to,
  ) => [
    for (final l in logs)
      if (!l.date.isBefore(from) && !l.date.isAfter(to)) l,
  ];

  static List<WorkoutLog> thisWeek(List<WorkoutLog> logs, DateTime today) {
    final start = weekStart(today);
    return between(logs, start, start.add(const Duration(days: 6)));
  }

  /// Today's plan from the program (Allen, 2026-12-19): the schedule row
  /// is 7 days read in order; a workout day waits until it is done; rest
  /// days pass by themselves and allow no training. One workout per day.
  static TodayPlan plan({
    required WorkoutProgram? program,
    required List<WorkoutLog> logs,
    required DateTime today,
    bool hasSession = false,
  }) {
    if (program == null || !program.ready) {
      return const TodayPlan(state: PlanState.needsProfile);
    }
    final todayRoutine = program.routineOn(today, today);
    final upcoming = program.nextAfter(today);
    final week = thisWeek(logs, today);
    WorkoutLog? todayLog;
    for (final l in week) {
      if (sameDay(l.date, today)) todayLog = l;
    }
    final rest = program.isRestOn(today, today);
    final PlanState state;
    if (!program.hasSchedule ||
        (!rest && todayRoutine == null) ||
        (rest && upcoming == null)) {
      state = PlanState.noRoutine;
    } else if (hasSession) {
      state = PlanState.inProgress;
    } else if (todayLog != null) {
      state = PlanState.doneToday;
    } else if (rest) {
      state = PlanState.restDay;
    } else {
      state = PlanState.ready;
    }
    return TodayPlan(
      state: state,
      todayRoutine: todayRoutine,
      todayStep: todayRoutine == null ? null : program.programDay,
      todayNumber: todayRoutine == null
          ? null
          : program.workoutNumber(program.programDay),
      upcoming: upcoming,
      upcomingNumber: upcoming?.step == null
          ? null
          : program.workoutNumber(upcoming!.step!),
      routineCount: program.routines.length,
      todayLog: todayLog,
      doneThisWeek: week.length,
      daysPerWeek: program.daysPerWeek,
    );
  }

  static WeekOverview overview(List<WorkoutLog> logs, DateTime today) {
    final week = thisWeek(logs, today);
    final seconds = week.fold<int>(0, (s, l) => s + l.duration.inSeconds);
    return WeekOverview(
      workouts: week.length,
      calories: week.fold(0.0, (s, l) => s + l.caloriesBurned),
      minutes: seconds ~/ 60,
    );
  }

  /// Weight pre-selected on a dumbbell set: the one used last time for
  /// this exercise when the user still owns it, else the lightest.
  static double? defaultDumbbell(List<double> owned, double? lastUsed) {
    if (owned.isEmpty) return null;
    if (lastUsed != null && owned.contains(lastUsed)) return lastUsed;
    return owned.reduce((a, b) => a < b ? a : b);
  }
}
