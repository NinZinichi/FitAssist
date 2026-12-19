import 'dart:typed_data';

import '../../../core/utils/dumbbell_plates.dart';
import '../../onboarding/domain/sign_up_draft.dart';
import 'user_profile.dart';

/// Talking to the server about the signed-in user's profile. Screens use
/// only this, so tests can use a pretend version. Every method throws an
/// AuthFailure with plain words when it fails.
abstract class ProfileRepository {
  /// The profile with its latest weight, pain areas and allergies.
  Future<UserProfile> load();

  /// Today's daily target (made now if it does not exist yet). Null when
  /// the profile is missing answers the formulas need.
  Future<DailyTarget?> todayTarget();

  /// Calories eaten on [today] (Philippine date), from the food log.
  Future<double> eatenOn(DateTime today);

  /// Account & Personal Info. [contact] is 11 digits.
  Future<void> saveAccount({
    required String firstName,
    required String middleName,
    required String lastName,
    required String contact,
  });

  /// Physical Characteristics. A [weightKg] is saved as today's weight
  /// (weight history keeps the older days); null = weight unchanged.
  Future<void> saveBody({
    required String sex,
    required DateTime birthdate,
    required double heightCm,
    double? weightKg,
  });

  Future<void> saveActivity(double factor);

  /// Fitness Level & Schedule. A new level or days per week starts the
  /// program again at Day 1; past workouts stay as they were.
  Future<void> saveFitness({
    required String level,
    required String equipment,
    required List<double> dumbbells,
    String? dumbbellKind,
    List<Plate> plates = const [],
    required int daysPerWeek,
  });

  Future<void> saveGoal(String goal);

  /// Pain areas, allergies and foods to avoid, all at once.
  Future<void> saveConditions(SignUpDraft draft);

  /// Every answer at once, for an account that has none yet.
  Future<void> saveAllAnswers(SignUpDraft draft);

  /// Today's weight (a second log today replaces the first).
  Future<void> logWeight(double kg);

  /// Uploads a new profile photo ([extension]: jpg, png or webp), points
  /// the profile at it and removes the old file. Returns the new path.
  Future<String> uploadPhoto(Uint8List bytes, String extension);

  /// Back to initials: removes the photo file and the profile's link.
  Future<void> removePhoto();

  /// The photo file's bytes.
  Future<Uint8List> downloadPhoto(String path);
}
