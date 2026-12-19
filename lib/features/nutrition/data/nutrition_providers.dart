import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/nutrition_controller.dart';

/// The Meals tab and Home's meal cards. main.dart gives the real one;
/// tests give one with a pretend server.
final nutritionControllerProvider = Provider<NutritionController>(
  (ref) =>
      throw UnimplementedError('Set nutritionControllerProvider in main.dart'),
);
