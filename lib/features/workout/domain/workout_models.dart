/// Workout data as the app uses it (SPEC section 4).
library;

import '../../../core/utils/dumbbell_plates.dart';

export '../../../core/utils/dumbbell_plates.dart' show Plate;

/// One exercise line of a coach's routine, e.g. "Reverse Lunge, 3 × 10 each leg".
class RoutineLine {
  const RoutineLine({
    required this.id,
    required this.position,
    required this.exerciseId,
    required this.name,
    required this.usesDumbbell,
    this.dumbbellCount,
    required this.muscleGroup,
    required this.sets,
    required this.targetMin,
    required this.targetMax,
    required this.unit,
    this.perSide,
    this.replaces,
    this.painAreas = const [],
  });

  /// The routine line's id (routine_exercises.id).
  final int id;
  final int position;
  final int exerciseId;
  final String name;
  final bool usesDumbbell;

  /// Dumbbells used at once: 1 or 2 (Allen, 2026-12-19); null for
  /// bodyweight.
  final int? dumbbellCount;
  final String muscleGroup;
  final int sets;
  final int targetMin;
  final int targetMax;

  /// 'reps' or 'seconds' (a hold).
  final String unit;

  /// 'leg', 'side' or 'arm' for "12 each leg"; null otherwise.
  final String? perSide;

  /// Safety filter (3.5): the exercise this one takes the place of, and the
  /// user's pain areas it was changed for. Null and empty = not changed.
  final String? replaces;
  final List<String> painAreas;

  /// "Changed for your knee pain", or null.
  String? get changedNote =>
      replaces == null ? null : 'Changed for your ${painText(painAreas)}';

  /// "knee pain", "knee and lower back pain".
  static String painText(List<String> areas) =>
      '${areas.map((a) => a.toLowerCase()).join(' and ')} pain'.trim();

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
    'dumbbell_count': dumbbellCount,
    'muscle_group': muscleGroup,
    'sets': sets,
    'target_min': targetMin,
    'target_max': targetMax,
    'unit': unit,
    'per_side': perSide,
    'replaces': replaces,
    'pain_areas': painAreas,
  };

  factory RoutineLine.fromJson(Map<String, Object?> j) => RoutineLine(
    id: (j['id'] as num).toInt(),
    position: (j['position'] as num).toInt(),
    exerciseId: (j['exercise_id'] as num).toInt(),
    name: j['name'] as String,
    usesDumbbell: j['uses_dumbbell'] == true,
    dumbbellCount: (j['dumbbell_count'] as num?)?.toInt(),
    muscleGroup: j['muscle_group'] as String,
    sets: (j['sets'] as num).toInt(),
    targetMin: (j['target_min'] as num).toInt(),
    targetMax: (j['target_max'] as num).toInt(),
    unit: j['unit'] as String,
    perSide: j['per_side'] as String?,
    replaces: j['replaces'] as String?,
    painAreas: [for (final a in (j['pain_areas'] as List? ?? const [])) '$a'],
  );
}

/// An exercise the safety filter took out of the user's routine.
class LeftOut {
  const LeftOut(this.name, this.painAreas);
  final String name;
  final List<String> painAreas;

  /// "Left out for your knee pain: Jump Squat".
  String get note =>
      'Left out for your ${RoutineLine.painText(painAreas)}: $name';

  Map<String, Object?> toJson() => {'name': name, 'pain_areas': painAreas};

  factory LeftOut.fromJson(Map<String, Object?> j) => LeftOut(
    j['name'] as String,
    [for (final a in (j['pain_areas'] as List? ?? const [])) '$a'],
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
    this.restSeconds = 30,
    required this.lines,
    this.leftOut = const [],
  });

  final int id;
  final String level;
  final String equipment;
  final int dayNumber;

  /// The coach's day title (Beginner routines have none).
  final String? title;

  /// Rest between sets (set by the admin since 3.5).
  final int restSeconds;

  /// The exercises as this user does them (after the safety filter).
  final List<RoutineLine> lines;
  final List<LeftOut> leftOut;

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
    'rest_seconds': restSeconds,
    'lines': [for (final l in lines) l.toJson()],
    'left_out': [for (final l in leftOut) l.toJson()],
  };

  /// From the phone's own copy ("level") or the database ("fitness_level").
  factory Routine.fromJson(Map<String, Object?> j) => Routine(
    id: (j['id'] as num).toInt(),
    level: (j['fitness_level'] ?? j['level']) as String,
    equipment: j['equipment'] as String,
    dayNumber: (j['day_number'] as num).toInt(),
    title: j['title'] as String?,
    restSeconds: (j['rest_seconds'] as num?)?.toInt() ?? 30,
    lines: [
      for (final l in (j['lines'] as List))
        RoutineLine.fromJson((l as Map).cast<String, Object?>()),
    ],
    leftOut: [
      for (final l in (j['left_out'] as List? ?? const []))
        LeftOut.fromJson((l as Map).cast<String, Object?>()),
    ],
  );
}

/// What the Workout tab needs from the profile, plus the user's routines
/// and program.
class WorkoutProgram {
  const WorkoutProgram({
    required this.onboardingCompleted,
    this.level,
    this.equipment,
    this.daysPerWeek,
    this.schedule = const {},
    this.programDay = 1,
    this.programDayFrom,
    this.dumbbells = const [],
    this.plates = const [],
    this.routines = const [],
  });

  final bool onboardingCompleted;
  final String? level;
  final String? equipment;
  final int? daysPerWeek;

  /// The 7 program days for the user's level and days per week, read in
  /// order and repeated (Allen's table; Allen, 2026-12-19): Day 1 ... Day 7
  /// to routine day number; null = rest day. Empty when not found.
  final Map<int, int?> schedule;

  /// The next program day (1-7), kept by the database. A workout day waits
  /// until it is done; rest days pass by themselves; Day 1 again after a
  /// new level or days per week (Allen, 2026-12-19).
  final int programDay;

  /// First Philippine date [programDay] can happen; the days before it are
  /// the rest days in between. Null = any day.
  final DateTime? programDayFrom;

  /// The user's own dumbbells (kg), lightest first (fixed dumbbells).
  final List<double> dumbbells;

  /// Adjustable dumbbells: the plates owned (Allen, 2026-12-19). Not empty
  /// = adjustable; the weights come from the plates.
  final List<Plate> plates;

  /// The routines in the user's program, by routine number.
  final List<Routine> routines;

  bool get ready =>
      onboardingCompleted &&
      level != null &&
      equipment != null &&
      daysPerWeek != null;

  /// Workout-day number (1 to days per week) of program day [step], as
  /// shown on My Program and Home ("Day 2"); rest days are not counted
  /// (Allen, 2026-12-19). Null on a rest day.
  int? workoutNumber(int step) {
    if (schedule[step] == null) return null;
    var n = 0;
    for (var s = 1; s <= step; s++) {
      if (schedule[s] != null) n++;
    }
    return n;
  }

  /// All 7 program days are in the schedule.
  bool get hasSchedule => schedule.length == 7;

  /// The safety filter leaves no exercise on any day.
  bool get nothingLeft =>
      hasSchedule && schedule.values.every((day) => day == null);

  Routine? routineByDay(int? dayNumber) {
    if (dayNumber == null) return null;
    for (final r in routines) {
      if (r.dayNumber == dayNumber) return r;
    }
    return null;
  }

  /// The program day (1-7) on [day], seen from [today]: the waiting day
  /// falls on [today] (or on [programDayFrom] when that is later), the
  /// days before it are the rest days in between, and the days after it
  /// follow in order as if each workout is done on its day.
  int stepOn(DateTime day, DateTime today) {
    final from = programDayFrom;
    final base = from != null && from.isAfter(today) ? from : today;
    final k = _days(base, day);
    return (programDay - 1 + k) % 7 + 1;
  }

  /// [day] is a rest day, seen from [today].
  bool isRestOn(DateTime day, DateTime today) {
    final from = programDayFrom;
    if (from != null && day.isBefore(from)) return true;
    return schedule[stepOn(day, today)] == null;
  }

  /// The routine on [day], seen from [today] (null on a rest day).
  Routine? routineOn(DateTime day, DateTime today) =>
      isRestOn(day, today) ? null : routineByDay(schedule[stepOn(day, today)]);

  /// The program from [today] for [count] days, as if each workout is
  /// done on its day (dates move later when one is skipped).
  List<PlannedDay> coming(DateTime today, {int count = 7}) => [
    for (var i = 0; i < count; i++)
      () {
        final d = DateTime.utc(today.year, today.month, today.day + i);
        return PlannedDay(d, stepOn(d, today), routineOn(d, today));
      }(),
  ];

  /// The first workout day after [today] (within the next 7 days).
  UpcomingWorkout? nextAfter(DateTime today) {
    for (final p in coming(today, count: 8).skip(1)) {
      final r = p.routine;
      if (r != null) return UpcomingWorkout(p.date, r, p.step);
    }
    return null;
  }

  static int _days(DateTime from, DateTime to) => DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
}

/// One coming day of the program: its date, program day (1-7) and routine
/// (null = rest day).
class PlannedDay {
  const PlannedDay(this.date, this.step, this.routine);
  final DateTime date;
  final int step;
  final Routine? routine;
}

/// A coming workout day, its routine and program day.
class UpcomingWorkout {
  const UpcomingWorkout(this.date, this.routine, [this.step]);
  final DateTime date;
  final Routine routine;
  final int? step;
}

/// A finished workout as saved by the database (values as of that day).
class WorkoutLog {
  const WorkoutLog({
    required this.id,
    required this.date,
    required this.dayNumber,
    this.programDay,
    this.workoutDay,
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

  /// Program day (1-7) this workout was (Allen, 2026-12-19).
  final int? programDay;

  /// "Day N" of that day (rest days not counted), kept by the database.
  final int? workoutDay;

  /// "Day 4" (Allen, 2026-12-19), or "Routine 2" for a workout without one.
  String get dayLabel =>
      workoutDay == null ? 'Routine $dayNumber' : 'Day $workoutDay';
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
    this.dumbbellCount,
    this.perSide,
  });

  final int position;
  final int setNumber;
  final String exerciseName;
  final String unit;
  final int value;
  final double? dumbbellKg;
  final int? dumbbellCount;
  final String? perSide;
}
