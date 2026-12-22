import 'dart:typed_data';

import 'exercise_info.dart';
import 'exercise_library.dart';
import 'workout_models.dart';

/// Talking to the server about workouts. Screens use only this, so tests
/// can use a pretend version. Every method throws an AuthFailure with
/// plain words when it fails.
abstract class WorkoutRepository {
  /// The profile's workout settings and the routines of its program, after
  /// the safety filter (`my_program()`).
  Future<WorkoutProgram> loadProgram();

  /// Tells the server that this routine is started now (`start_workout()`).
  /// It keeps a copy, so an admin's edit never spoils the workout. Gives
  /// the routine's lines as they are at this moment.
  Future<List<RoutineLine>> startWorkout(int routineId);

  /// Workouts from [from] to [to] (Philippine dates, both included).
  Future<List<WorkoutLog>> logsBetween(DateTime from, DateTime to);

  /// The saved sets of one workout, in order.
  Future<List<WorkoutSetRecord>> setsOf(int logId);

  /// The dumbbell (kg) used last time for each of these exercises.
  Future<Map<int, double>> lastDumbbells(List<int> exerciseIds);

  /// Pictures, steps and muscles of these exercises, by exercise id.
  Future<Map<int, ExerciseInfo>> exerciseInfo(List<int> exerciseIds);

  /// Every exercise, for the Workout Library.
  Future<List<LibraryExercise>> libraryExercises();

  /// A picture or GIF from the private online folder.
  Future<Uint8List> picture(String path);

  /// Saves a finished workout with its sets, all or nothing
  /// (`save_workout()`). The database works out the date, weight, MET and
  /// calories burned.
  Future<WorkoutLog> saveWorkout({
    required int routineId,
    required DateTime startedAt,
    required DateTime completedAt,
    required List<Map<String, Object?>> sets,
  });
}

/// Keeps a workout in progress on the phone, one per account.
abstract class WorkoutSessionStore {
  Future<String?> read(String userId);
  Future<void> write(String userId, String json);
  Future<void> clear(String userId);
}

/// Phone features used during a workout.
abstract class WorkoutDevice {
  /// Plays the phone's notification sound (quiet when the phone is on
  /// silent): when a rest timer or a hold countdown ends.
  Future<void> ring();

  /// Keeps the screen on during a workout.
  Future<void> keepAwake(bool on);
}
