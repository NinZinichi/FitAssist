/// Workout data as the app uses it (SPEC section 4).
library;

/// One exercise line of a coach's routine, e.g. "Reverse Lunge, 3 × 10 each leg".
class RoutineLine {
  const RoutineLine({
    required this.id,
    required this.position,
    required this.exerciseId,
    required this.name,
    required this.usesDumbbell,
    required this.muscleGroup,
    required this.sets,
    required this.targetMin,
    required this.targetMax,
    required this.unit,
    this.perSide,
  });

  /// The routine line's id (routine_exercises.id).
  final int id;
  final int position;
  final int exerciseId;
  final String name;
  final bool usesDumbbell;
  final String muscleGroup;
  final int sets;
  final int targetMin;
  final int targetMax;

  /// 'reps' or 'seconds' (a hold).
  final String unit;

  /// 'leg', 'side' or 'arm' for "12 each leg"; null otherwise.
  final String? perSide;

  bool get isHold => unit == 'seconds';

  /// Pre-filled reps / hold seconds: the top of the range
  /// (Allen, 2026-12-18: "8-10" -> 10).
  int get prefill => targetMax;

  /// "8–10 reps", "12 reps each leg", "30–45 s".
  String get targetLabel {
    final range = targetMin == targetMax
        ? '$targetMax'
        : '$targetMin–$targetMax';
    if (isHold) return '$range s';
    final side = perSide == null ? '' : ' each $perSide';
    return '$range reps$side';
  }

  /// "3 × 8–10 reps".
  String get planLabel => '$sets × $targetLabel';

  Map<String, Object?> toJson() => {
    'id': id,
    'position': position,
    'exercise_id': exerciseId,
    'name': name,
    'uses_dumbbell': usesDumbbell,
    'muscle_group': muscleGroup,
    'sets': sets,
    'target_min': targetMin,
    'target_max': targetMax,
    'unit': unit,
    'per_side': perSide,
  };

  factory RoutineLine.fromJson(Map<String, Object?> j) => RoutineLine(
    id: (j['id'] as num).toInt(),
    position: (j['position'] as num).toInt(),
    exerciseId: (j['exercise_id'] as num).toInt(),
    name: j['name'] as String,
    usesDumbbell: j['uses_dumbbell'] == true,
    muscleGroup: j['muscle_group'] as String,
    sets: (j['sets'] as num).toInt(),
    targetMin: (j['target_min'] as num).toInt(),
    targetMax: (j['target_max'] as num).toInt(),
    unit: j['unit'] as String,
    perSide: j['per_side'] as String?,
  );
}

/// One coach's routine (one "day" of a level + equipment).
class Routine {
  const Routine({
    required this.id,
    required this.level,
    required this.equipment,
    required this.dayNumber,
    this.title,
    required this.lines,
  });

  final int id;
  final String level;
  final String equipment;
  final int dayNumber;

  /// The coach's day title (Beginner routines have none).
  final String? title;
  final List<RoutineLine> lines;

  String get name => 'Routine $dayNumber';
  int get totalSets => lines.fold(0, (sum, l) => sum + l.sets);

  /// "13 exercises • 39 sets".
  String get sizeLabel {
    final ex = lines.length == 1 ? '1 exercise' : '${lines.length} exercises';
    final sets = totalSets == 1 ? '1 set' : '$totalSets sets';
    return '$ex • $sets';
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'level': level,
    'equipment': equipment,
    'day_number': dayNumber,
    'title': title,
    'lines': [for (final l in lines) l.toJson()],
  };

  factory Routine.fromJson(Map<String, Object?> j) => Routine(
    id: (j['id'] as num).toInt(),
    level: j['level'] as String,
    equipment: j['equipment'] as String,
    dayNumber: (j['day_number'] as num).toInt(),
    title: j['title'] as String?,
    lines: [
      for (final l in (j['lines'] as List))
        RoutineLine.fromJson((l as Map).cast<String, Object?>()),
    ],
  );
}

/// What the Workout tab needs from the profile, plus the user's routines
/// and weekly schedule.
class WorkoutProgram {
  const WorkoutProgram({
    required this.onboardingCompleted,
    this.level,
    this.equipment,
    this.daysPerWeek,
    this.schedule = const {},
    this.dumbbells = const [],
    this.routines = const [],
  });

  final bool onboardingCompleted;
  final String? level;
  final String? equipment;
  final int? daysPerWeek;

  /// The weekly plan for the user's level and days per week (Allen's
  /// table, 2026-12-18): weekday (1 = Monday ... 7 = Sunday) to routine
  /// day number; null = rest day. Empty when not found.
  final Map<int, int?> schedule;

  /// The user's own dumbbells (kg), lightest first.
  final List<double> dumbbells;

  /// The routines of the user's level and equipment, by day number.
  final List<Routine> routines;

  bool get ready =>
      onboardingCompleted &&
      level != null &&
      equipment != null &&
      daysPerWeek != null;

  /// All 7 weekdays are in the schedule.
  bool get hasSchedule => schedule.length == 7;

  /// The routine day planned for [day] (null = rest day or no schedule).
  int? plannedDay(DateTime day) => schedule[day.weekday];

  /// [day] is a rest day in the schedule.
  bool isRestDay(DateTime day) =>
      schedule.containsKey(day.weekday) && schedule[day.weekday] == null;

  Routine? routineByDay(int? dayNumber) {
    if (dayNumber == null) return null;
    for (final r in routines) {
      if (r.dayNumber == dayNumber) return r;
    }
    return null;
  }

  /// The routine planned for [day] (null on a rest day).
  Routine? routineOn(DateTime day) => routineByDay(plannedDay(day));

  /// The first training day after [day] (within the next 7 days).
  UpcomingWorkout? nextAfter(DateTime day) {
    for (var i = 1; i <= 7; i++) {
      final d = DateTime.utc(day.year, day.month, day.day + i);
      final r = routineOn(d);
      if (r != null) return UpcomingWorkout(d, r);
    }
    return null;
  }
}

/// A coming training day and its routine.
class UpcomingWorkout {
  const UpcomingWorkout(this.date, this.routine);
  final DateTime date;
  final Routine routine;
}

/// A finished workout as saved by the database (values as of that day).
class WorkoutLog {
  const WorkoutLog({
    required this.id,
    required this.date,
    required this.dayNumber,
    required this.level,
    required this.equipment,
    this.routineTitle,
    required this.startedAt,
    required this.completedAt,
    required this.weightKg,
    required this.met,
    required this.caloriesBurned,
  });

  final int id;

  /// Philippine date the workout was started (Allen, 2026-12-18).
  final DateTime date;
  final int dayNumber;
  final String level;
  final String equipment;
  final String? routineTitle;
  final DateTime startedAt;
  final DateTime completedAt;
  final double weightKg;
  final double met;

  /// SPEC 6b formula 7, worked out by the database (at most 3 hours).
  final double caloriesBurned;

  /// Real time spent (not capped).
  Duration get duration => completedAt.difference(startedAt);
}

/// One saved set, for the workout details.
class WorkoutSetRecord {
  const WorkoutSetRecord({
    required this.position,
    required this.setNumber,
    required this.exerciseName,
    required this.unit,
    required this.value,
    this.dumbbellKg,
    this.perSide,
  });

  final int position;
  final int setNumber;
  final String exerciseName;
  final String unit;
  final int value;
  final double? dumbbellKg;
  final String? perSide;
}
