import 'dart:convert';
import 'dart:typed_data';

import 'package:fitassist/core/utils/ph_date.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/workout/data/supabase_workout_repository.dart';
import 'package:fitassist/features/workout/domain/exercise_info.dart';
import 'package:fitassist/features/workout/domain/exercise_library.dart';
import 'package:fitassist/features/workout/domain/workout_models.dart';
import 'package:fitassist/features/workout/domain/workout_repository.dart';
import 'package:fitassist/features/workout/domain/workout_rules.dart';

/// A pretend clock that tests move by hand.
class FakeClock {
  FakeClock([DateTime? start]) : now = start ?? DateTime.now().toUtc();
  DateTime now;
  void advance(Duration d) => now = now.add(d);
  DateTime call() => now;
}

/// Wednesday 2026-12-16, 10:00 in the Philippines (02:00 world time).
DateTime wednesdayMorning() => DateTime.utc(2026, 12, 16, 2);

/// Thursday 2026-12-17, 10:00 in the Philippines.
DateTime thursdayMorning() => DateTime.utc(2026, 12, 17, 2);

/// Made-up TEST routines (not the coach's): small, so tests stay short.
abstract final class TestRoutines {
  static const squat = RoutineLine(
    id: 101,
    position: 1,
    exerciseId: 1,
    name: 'TEST Squat',
    usesDumbbell: false,
    muscleGroup: 'Legs',
    sets: 2,
    targetMin: 8,
    targetMax: 10,
    unit: 'reps',
  );
  static const lunge = RoutineLine(
    id: 102,
    position: 2,
    exerciseId: 2,
    name: 'TEST Lunge',
    usesDumbbell: false,
    muscleGroup: 'Legs',
    sets: 1,
    targetMin: 12,
    targetMax: 12,
    unit: 'reps',
    perSide: 'leg',
  );
  static const plank = RoutineLine(
    id: 103,
    position: 3,
    exerciseId: 3,
    name: 'TEST Plank',
    usesDumbbell: false,
    muscleGroup: 'Abs',
    sets: 1,
    targetMin: 30,
    targetMax: 45,
    unit: 'seconds',
  );
  static const curl = RoutineLine(
    id: 201,
    position: 1,
    exerciseId: 20,
    name: 'TEST Curl',
    usesDumbbell: true,
    dumbbellCount: 2,
    muscleGroup: 'Biceps',
    sets: 2,
    targetMin: 10,
    targetMax: 12,
    unit: 'reps',
  );

  static const beginner = Routine(
    id: 11,
    level: 'beginner',
    equipment: 'bodyweight',
    dayNumber: 1,
    lines: [squat, lunge, plank],
  );

  static const intermediate1 = Routine(
    id: 21,
    level: 'intermediate',
    equipment: 'dumbbells',
    dayNumber: 1,
    title: 'TEST Arms Day',
    lines: [curl, squat],
  );
  static const intermediate2 = Routine(
    id: 22,
    level: 'intermediate',
    equipment: 'dumbbells',
    dayNumber: 2,
    title: 'TEST Legs Day',
    lines: [lunge],
  );

  /// Allen's weekly schedule table (2026-12-18), the same rows as
  /// supabase/seed/workout_schedule.sql: Monday ... Sunday, 0 = rest day.
  static const _table = <String, List<int>>{
    'advanced 3': [1, 0, 2, 0, 3, 0, 0],
    'advanced 4': [1, 2, 0, 3, 1, 0, 0],
    'advanced 5': [1, 2, 3, 0, 1, 2, 0],
    'advanced 6': [1, 2, 3, 1, 2, 3, 0],
    'advanced 7': [1, 2, 3, 1, 2, 3, 1],
    'intermediate 3': [1, 0, 2, 0, 1, 0, 0],
    'intermediate 4': [1, 2, 0, 1, 2, 0, 0],
    'intermediate 5': [1, 2, 0, 1, 2, 1, 0],
    'intermediate 6': [1, 2, 1, 2, 1, 2, 0],
    'intermediate 7': [1, 2, 1, 2, 1, 2, 1],
    'beginner 3': [1, 0, 1, 0, 1, 0, 0],
    'beginner 4': [1, 1, 0, 1, 1, 0, 0],
    'beginner 5': [1, 1, 1, 1, 1, 0, 0],
    'beginner 6': [1, 1, 1, 1, 1, 1, 0],
    'beginner 7': [1, 1, 1, 1, 1, 1, 1],
  };

  /// Program day (1-7) -> routine day, null = rest day.
  static Map<int, int?> schedule(String level, int days) {
    final row = _table['$level $days']!;
    return {for (var i = 0; i < 7; i++) i + 1: row[i] == 0 ? null : row[i]};
  }

  /// Beginner, 3 days/week (R1 Rest R1 Rest R1 Rest Rest). Starts at
  /// [day] (default Day 1, waiting) from [from] (null = any day).
  static WorkoutProgram beginnerProgram({
    int days = 3,
    int day = 1,
    DateTime? from,
  }) => WorkoutProgram(
    onboardingCompleted: true,
    level: 'beginner',
    equipment: 'bodyweight',
    daysPerWeek: days,
    schedule: schedule('beginner', days),
    programDay: day,
    programDayFrom: from,
    routines: const [beginner],
  );

  /// Intermediate dumbbells, 7 days/week (R1 R2 R1 R2 R1 R2 R1). Day 1 =
  /// Routine 1, Day 2 = Routine 2.
  static WorkoutProgram dumbbellProgram({
    int days = 7,
    int day = 1,
    DateTime? from,
    List<Plate> plates = const [],
  }) => WorkoutProgram(
    onboardingCompleted: true,
    level: 'intermediate',
    equipment: 'dumbbells',
    daysPerWeek: days,
    schedule: schedule('intermediate', days),
    programDay: day,
    programDayFrom: from,
    dumbbells: plates.isEmpty ? const [5, 10] : const [],
    plates: plates,
    routines: const [intermediate1, intermediate2],
  );

  /// [p] moved on after doing its current day on [date], like the
  /// database: the next day, rest days taking one calendar day each.
  static WorkoutProgram advanced(WorkoutProgram p, DateTime date) {
    var step = p.programDay;
    var d = date;
    for (var i = 0; i < 7; i++) {
      step = step % 7 + 1;
      d = DateTime.utc(d.year, d.month, d.day + 1);
      if (p.schedule[step] != null) break;
    }
    return WorkoutProgram(
      onboardingCompleted: p.onboardingCompleted,
      level: p.level,
      equipment: p.equipment,
      daysPerWeek: p.daysPerWeek,
      schedule: p.schedule,
      programDay: step,
      programDayFrom: d,
      dumbbells: p.dumbbells,
      routines: p.routines,
    );
  }
}

/// Pretend workout server. Saving follows the same rules as the database:
/// formula 7 (MET × kg × hours, at most 3 hours), the Philippine date the
/// workout was started, one per day, and the program (a workout day waits,
/// rest days pass by themselves; Allen, 2026-12-19).
class FakeWorkoutRepository implements WorkoutRepository {
  FakeWorkoutRepository({WorkoutProgram? program, this.weightKg = 70})
    : program = program ?? TestRoutines.beginnerProgram();

  WorkoutProgram program;
  final double weightKg;
  final logs = <WorkoutLog>[];
  final savedSets = <int, List<Map<String, Object?>>>{};
  final lastKg = <int, double>{};
  bool offline = false;
  int saves = 0;

  void _check() {
    if (offline) throw const AuthFailure(AuthMessages.noInternet);
  }

  /// A finished workout on [day] (Philippine date), [minutes] long.
  WorkoutLog addLog(DateTime day, {int minutes = 30, int dayNumber = 1}) {
    final start = DateTime.utc(day.year, day.month, day.day, 1);
    final log = _makeLog(
      start,
      start.add(Duration(minutes: minutes)),
      dayNumber,
      program.equipment ?? 'bodyweight',
    );
    logs.add(log);
    return log;
  }

  WorkoutLog _makeLog(
    DateTime start,
    DateTime end,
    int dayNumber,
    String equipment,
  ) {
    final met = equipment == 'dumbbells' ? 3.5 : 3.0;
    final hours = end.difference(start).inSeconds / 3600;
    return WorkoutLog(
      id: logs.length + 1,
      date: PhDate.today(start),
      dayNumber: dayNumber,
      programDay: program.programDay,
      workoutDay: program.workoutNumber(program.programDay),
      level: program.level ?? 'beginner',
      equipment: equipment,
      startedAt: start,
      completedAt: end,
      weightKg: weightKg,
      met: met,
      caloriesBurned: met * weightKg * (hours > 3 ? 3 : hours),
    );
  }

  @override
  Future<WorkoutProgram> loadProgram() async {
    _check();
    return program;
  }

  /// What an admin changes while this routine is being started.
  WorkoutProgram? changedAtStart;
  int starts = 0;

  /// The routine as the user started it, like the database's copy.
  Routine? started;

  @override
  Future<List<RoutineLine>> startWorkout(int routineId) async {
    _check();
    starts++;
    program = changedAtStart ?? program;
    started = program.routines.firstWhere((r) => r.id == routineId);
    return started!.lines;
  }

  @override
  Future<List<WorkoutLog>> logsBetween(DateTime from, DateTime to) async {
    _check();
    return WorkoutRules.between(logs, from, to);
  }

  @override
  Future<List<WorkoutSetRecord>> setsOf(int logId) async {
    _check();
    final routineLines = {
      for (final r in program.routines)
        for (final l in r.lines) l.id: l,
    };
    return [
      for (final s in savedSets[logId] ?? const <Map<String, Object?>>[])
        WorkoutSetRecord(
          position: s['position'] as int,
          setNumber: s['set_number'] as int,
          exerciseName: routineLines[s['routine_exercise_id']]!.name,
          unit: routineLines[s['routine_exercise_id']]!.unit,
          value: s['actual_value'] as int,
          dumbbellKg: s['dumbbell_kg'] as double?,
          dumbbellCount: s['dumbbell_kg'] == null
              ? null
              : routineLines[s['routine_exercise_id']]!.dumbbellCount,
          perSide: routineLines[s['routine_exercise_id']]!.perSide,
        ),
    ];
  }

  @override
  Future<Map<int, double>> lastDumbbells(List<int> exerciseIds) async {
    _check();
    return {
      for (final id in exerciseIds)
        if (lastKg[id] != null) id: lastKg[id]!,
    };
  }

  /// By exercise id; empty = no exercise has a picture or steps.
  Map<int, ExerciseInfo> infos = const {};

  /// Every picture asked for, in order.
  final asked = <String>[];

  @override
  Future<Map<int, ExerciseInfo>> exerciseInfo(List<int> exerciseIds) async {
    _check();
    return {
      for (final id in exerciseIds) id: infos[id] ?? const ExerciseInfo(),
    };
  }

  List<LibraryExercise> library = const [];

  @override
  Future<List<LibraryExercise>> libraryExercises() async {
    _check();
    return library;
  }

  /// A white dot.
  static final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/'
    'PchI7wAAAABJRU5ErkJggg==',
  );

  @override
  Future<Uint8List> picture(String path) async {
    asked.add(path);
    _check();
    return _png;
  }

  @override
  Future<WorkoutLog> saveWorkout({
    required int routineId,
    required DateTime startedAt,
    required DateTime completedAt,
    required List<Map<String, Object?>> sets,
  }) async {
    _check();
    final routine = program.routines.firstWhere((r) => r.id == routineId);
    // The day the workout was started decides (Allen, 2026-12-18).
    final day = PhDate.today(startedAt);
    if (logs.any((l) => WorkoutRules.sameDay(l.date, day))) {
      throw const AuthFailure(WorkoutMessages.doneToday);
    }
    final from = program.programDayFrom;
    final planned = program.schedule[program.programDay];
    if ((from != null && day.isBefore(from)) || planned == null) {
      throw const AuthFailure(WorkoutMessages.restDay);
    }
    if (planned != routine.dayNumber) {
      throw const AuthFailure(WorkoutMessages.notToday);
    }
    for (final s in sets) {
      if ((s['actual_value'] as int) < 1) {
        throw const AuthFailure(AuthMessages.somethingWrong);
      }
    }
    final log = _makeLog(
      startedAt,
      completedAt,
      routine.dayNumber,
      routine.equipment,
    );
    logs.add(log);
    savedSets[log.id] = sets;
    saves++;
    program = TestRoutines.advanced(program, day);
    return log;
  }
}

class MemoryWorkoutStore implements WorkoutSessionStore {
  final data = <String, String>{};

  @override
  Future<String?> read(String userId) async => data[userId];

  @override
  Future<void> write(String userId, String json) async => data[userId] = json;

  @override
  Future<void> clear(String userId) async => data.remove(userId);
}

class FakeWorkoutDevice implements WorkoutDevice {
  int rings = 0;
  bool awake = false;

  @override
  Future<void> ring() async => rings++;

  @override
  Future<void> keepAwake(bool on) async => awake = on;
}
