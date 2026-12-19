/// The fixed choices of onboarding (SPEC section 3). The codes match the
/// database exactly; the labels are what the user sees.
library;

class Choice<T> {
  const Choice(this.value, this.label, [this.description]);
  final T value;
  final String label;
  final String? description;
}

abstract final class Sexes {
  static const all = [Choice('male', 'Male'), Choice('female', 'Female')];
}

/// Activity factors (SPEC 6b formula 3). Texts from mockup screen 03B.
abstract final class ActivityLevels {
  static const all = [
    Choice(
      1.2,
      'Inactive',
      'Never or rarely include physical activity in your day.',
    ),
    Choice(
      1.375,
      'Somewhat active',
      'Include light activity or moderate activity about two to three '
          'times a week.',
    ),
    Choice(
      1.55,
      'Active',
      'Include at least 30 minutes of moderate activity most days of the '
          'week, or 20 minutes of vigorous activity at least three days a '
          'week.',
    ),
    Choice(
      1.725,
      'Very active',
      'Include large amounts of moderate or vigorous activity in your day.',
    ),
  ];
}

abstract final class FitnessLevels {
  static const all = [
    Choice('beginner', 'Beginner'),
    Choice('intermediate', 'Intermediate'),
    Choice('advanced', 'Advanced'),
  ];
}

abstract final class Equipments {
  static const bodyweight = 'bodyweight';
  static const dumbbells = 'dumbbells';
  static const all = [
    Choice(bodyweight, 'Bodyweight'),
    Choice(dumbbells, 'Bodyweight + Dumbbells'),
  ];
}

/// Fixed dumbbells (one weight each) or adjustable ones (plates on a
/// handle; only the plates count). Allen, 2026-12-19.
abstract final class DumbbellKinds {
  static const fixed = 'fixed';
  static const adjustable = 'adjustable';
  static const all = [
    Choice(fixed, 'Fixed weights'),
    Choice(adjustable, 'Adjustable (plates)'),
  ];
}

/// Quick picks for "which dumbbells do you own" (kg). Users can add others.
abstract final class DumbbellWeights {
  static const quickPicks = [1.0, 2.0, 3.0, 5.0, 8.0, 10.0, 12.0, 15.0, 20.0];
  static const min = 0.5;
  static const max = 100.0;
  static const maxCount = 20;
}

/// 5.0 -> "5", 7.5 -> "7.5", 1.25 -> "1.25".
String kgText(double w) {
  if (w == w.roundToDouble()) return w.toStringAsFixed(0);
  return w.toString();
}

/// 3 to 7 days a week (SPEC section 3).
abstract final class DaysPerWeek {
  static const all = [3, 4, 5, 6, 7];
}

/// Only these 3 goals (Allen, 2026-12-18: Endurance removed).
abstract final class Goals {
  static const all = [
    Choice('general_fitness', 'General Fitness'),
    Choice('muscle_gain', 'Muscle Gain'),
    Choice('fat_loss', 'Fat Loss'),
  ];
}

/// Same list as the database table pain_areas. No "Other" (SPEC section 3).
abstract final class PainAreas {
  static const all = [
    Choice('knee', 'Knee'),
    Choice('lower_back', 'Lower back'),
    Choice('shoulder', 'Shoulder'),
    Choice('wrist_elbow', 'Wrist / Elbow'),
    Choice('neck_upper_back', 'Neck / Upper back'),
    Choice('ankle_foot', 'Ankle / Foot'),
    Choice('hip', 'Hip'),
  ];
}

/// Same list as the database table allergens. "Others" = typed by the user.
abstract final class Allergens {
  static const all = [
    Choice('seafood', 'Seafood / Fish'),
    Choice('eggs', 'Eggs'),
    Choice('dairy', 'Dairy'),
    Choice('peanuts', 'Peanuts'),
    Choice('soy_gluten', 'Soy / Gluten'),
  ];

  /// The database allows 1-60 letters for a typed allergy.
  static const otherMaxLength = 60;
}

/// The label for [value] in [choices] (or the value itself if not found).
String labelOf<T>(List<Choice<T>> choices, T? value) {
  for (final c in choices) {
    if (c.value == value) return c.label;
  }
  return value?.toString() ?? '';
}
