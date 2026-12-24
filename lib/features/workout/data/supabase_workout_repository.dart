import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/ph_date.dart';
import '../../auth/domain/auth_repository.dart';
import '../domain/exercise_info.dart';
import '../domain/exercise_library.dart';
import '../domain/workout_models.dart';
import '../domain/workout_repository.dart';

/// The real workout server calls (Supabase). The database's own rules
/// (RLS) make sure only the signed-in user's workouts are read or saved.
class SupabaseWorkoutRepository implements WorkoutRepository {
  SupabaseWorkoutRepository(this._client);

  final SupabaseClient _client;

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const AuthFailure(AuthMessages.somethingWrong);
    return id;
  }

  @override
  Future<WorkoutProgram> loadProgram() => _run(() async {
    final p = ((await _client.rpc<dynamic>('my_program')) as Map)
        .cast<String, dynamic>();
    final level = p['fitness_level'] as String?;
    final equipment = p['equipment'] as String?;
    final routines = [
      for (final r in (p['routines'] as List? ?? const []))
        Routine.fromJson((r as Map).cast<String, Object?>()),
    ];
    // The program: Day 1-7 in order -> routine number, null = rest.
    final schedule = <int, int?>{
      for (final s in (p['schedule'] as List? ?? const []))
        ((s as Map)['weekday'] as num).toInt(): (s['day_number'] as num?)
            ?.toInt(),
    };
    return WorkoutProgram(
      onboardingCompleted: p['onboarding_completed'] == true,
      level: level,
      equipment: equipment,
      daysPerWeek: (p['days_per_week'] as num?)?.toInt(),
      schedule: schedule,
      programDay: (p['program_day'] as num?)?.toInt() ?? 1,
      programDayFrom: p['program_day_from'] == null
          ? null
          : PhDate.fromDb(p['program_day_from'] as String),
      dumbbells: [
        for (final w in (p['dumbbell_weights_kg'] as List? ?? const []))
          (w as num).toDouble(),
      ]..sort(),
      plates: p['dumbbell_kind'] == 'adjustable'
          ? [
              for (final x in (p['dumbbell_plates'] as List? ?? const []))
                Plate.fromJson((x as Map).cast<String, Object?>()),
            ]
          : const [],
      routines: routines,
    );
  });

  @override
  Future<List<RoutineLine>> startWorkout(int routineId) => _run(() async {
    final lines = await _client.rpc<dynamic>(
      'start_workout',
      params: {'p_routine_id': routineId},
    );
    return [
      for (final l in lines as List)
        RoutineLine.fromJson((l as Map).cast<String, Object?>()),
    ];
  });

  @override
  Future<List<WorkoutLog>> logsBetween(DateTime from, DateTime to) =>
      _run(() async {
        final rows = await _client
            .from('workout_logs')
            .select()
            .eq('user_id', _uid)
            .gte('logged_date', PhDate.toDb(from))
            .lte('logged_date', PhDate.toDb(to))
            .order('logged_date', ascending: true);
        return [for (final r in rows) _log(r)];
      });

  WorkoutLog _log(Map r) => WorkoutLog(
    id: (r['id'] as num).toInt(),
    date: PhDate.fromDb(r['logged_date'] as String),
    dayNumber: (r['day_number'] as num).toInt(),
    programDay: (r['program_day'] as num?)?.toInt(),
    workoutDay: (r['workout_day'] as num?)?.toInt(),
    level: r['fitness_level'] as String,
    equipment: r['equipment'] as String,
    routineTitle: r['routine_title'] as String?,
    startedAt: DateTime.parse(r['started_at'] as String).toUtc(),
    completedAt: DateTime.parse(r['completed_at'] as String).toUtc(),
    weightKg: (r['weight_kg'] as num).toDouble(),
    met: (r['met'] as num).toDouble(),
    caloriesBurned: (r['calories_burned'] as num).toDouble(),
  );

  @override
  Future<List<WorkoutSetRecord>> setsOf(int logId) => _run(() async {
    final rows = await _client
        .from('workout_sets')
        .select(
          'position, set_number, exercise_name, unit, actual_value, '
          'dumbbell_kg, dumbbell_count, per_side',
        )
        .eq('workout_log_id', logId)
        .order('position', ascending: true)
        .order('set_number', ascending: true);
    return [
      for (final r in rows)
        WorkoutSetRecord(
          position: (r['position'] as num).toInt(),
          setNumber: (r['set_number'] as num).toInt(),
          exerciseName: r['exercise_name'] as String,
          unit: r['unit'] as String,
          value: (r['actual_value'] as num).toInt(),
          dumbbellKg: (r['dumbbell_kg'] as num?)?.toDouble(),
          dumbbellCount: (r['dumbbell_count'] as num?)?.toInt(),
          perSide: r['per_side'] as String?,
        ),
    ];
  });

  @override
  Future<Map<int, double>> lastDumbbells(List<int> exerciseIds) =>
      _run(() async {
        if (exerciseIds.isEmpty) return {};
        final rows = await _client
            .from('workout_sets')
            .select('exercise_id, dumbbell_kg')
            .eq('user_id', _uid)
            .inFilter('exercise_id', exerciseIds)
            .not('dumbbell_kg', 'is', null)
            .order('created_at', ascending: false)
            .order('id', ascending: false)
            .limit(500);
        final last = <int, double>{};
        for (final r in rows) {
          last.putIfAbsent(
            (r['exercise_id'] as num).toInt(),
            () => (r['dumbbell_kg'] as num).toDouble(),
          );
        }
        return last;
      });

  @override
  Future<Map<int, ExerciseInfo>> exerciseInfo(List<int> exerciseIds) => _run(
    () async {
      if (exerciseIds.isEmpty) return {};
      final rows = await _client
          .from('exercises')
          .select(
            'id, own_picture_path, picture_credit, picture_hidden, '
            'image_path, gif_path, instruction_steps, target_muscle, '
            'secondary_muscles',
          )
          .inFilter('id', exerciseIds);
      return {
        for (final r in rows) (r['id'] as num).toInt(): ExerciseInfo.fromDb(r),
      };
    },
  );

  @override
  Future<List<LibraryExercise>> libraryExercises() => _run(() async {
    // The server gives at most 1,000 rows at a time.
    const page = 1000;
    final all = <LibraryExercise>[];
    while (true) {
      final rows = await _client
          .from('exercises')
          .select(
            'id, name, body_part, target_muscle, equipment, image_path, '
            'own_picture_path, picture_hidden',
          )
          .order('id', ascending: true)
          .range(all.length, all.length + page - 1);
      all.addAll(rows.map(LibraryExercise.fromDb));
      if (rows.length < page) return all;
    }
  });

  @override
  Future<Uint8List> picture(String path) =>
      _run(() => _client.storage.from('exercise-media').download(path));

  @override
  Future<WorkoutLog> saveWorkout({
    required int routineId,
    required DateTime startedAt,
    required DateTime completedAt,
    required List<Map<String, Object?>> sets,
  }) => _run(() async {
    final result = await _client.rpc<dynamic>(
      'save_workout',
      params: {
        'p_routine_id': routineId,
        'p_started_at': startedAt.toUtc().toIso8601String(),
        'p_completed_at': completedAt.toUtc().toIso8601String(),
        'p_sets': sets,
      },
    );
    final row = result is List ? result.first : result;
    return _log(row as Map);
  });

  Future<T> _run<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AuthFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw AuthFailure(WorkoutMessages.fromServer(e.code, e.message));
    } catch (e) {
      final text = e.toString().toLowerCase();
      if (text.contains('socket') ||
          text.contains('clientexception') ||
          text.contains('failed host lookup')) {
        throw const AuthFailure(AuthMessages.noInternet);
      }
      throw const AuthFailure(AuthMessages.somethingWrong);
    }
  }
}

/// Plain words for the database's workout refusals.
abstract final class WorkoutMessages {
  static const doneToday =
      'You already finished a workout today. Come back tomorrow.';
  static const restDay =
      'This workout cannot be saved: that day is a rest day in your '
      'program (your plan changed).';
  static const notToday =
      'Your program changed: this is not the routine for today. '
      'End this workout and start the right one.';
  static const notNext =
      'Your program changed (new level or equipment). '
      'End this workout and start your new routine.';
  static const changed =
      'Your program was just changed. Go back and open it again.';
  static const needsProfile = 'Finish your fitness profile first.';

  static String fromServer(String? code, String message) {
    if (code == '23505') return doneToday;
    if (message.contains('rest day')) return restDay;
    if (message.contains('not the routine for this day')) return notToday;
    if (message.contains('not in your program') ||
        message.contains('not part of this routine')) {
      return notNext;
    }
    if (message.contains('Routine not found')) return changed;
    if (message.contains('Finish your fitness profile')) return needsProfile;
    return AuthMessages.somethingWrong;
  }
}
