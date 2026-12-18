import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/workout_controller.dart';

/// The Workout tab, Home's workout cards and the workout in progress.
/// main.dart gives the real one; tests give one with a pretend server.
final workoutControllerProvider = Provider<WorkoutController>(
  (ref) =>
      throw UnimplementedError('Set workoutControllerProvider in main.dart'),
);
