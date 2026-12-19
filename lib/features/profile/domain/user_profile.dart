import '../../../core/utils/dumbbell_plates.dart';
import '../../../core/utils/ph_date.dart';
import '../../auth/domain/contact_number.dart';
import '../../onboarding/domain/body_math.dart';
import '../../onboarding/domain/onboarding_options.dart';
import '../../onboarding/domain/sign_up_draft.dart';

/// The signed-in user's profile as saved in the database, with the latest
/// weight, pain areas and allergies.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    this.firstName = '',
    this.middleName = '',
    this.lastName = '',
    this.contact = '',
    this.sex,
    this.birthdate,
    this.heightCm,
    this.weightKg,
    this.activityFactor,
    this.fitnessLevel,
    this.equipment,
    this.dumbbellKind,
    this.dumbbells = const [],
    this.plates = const [],
    this.daysPerWeek,
    this.goal,
    this.painAreas = const {},
    this.allergens = const {},
    this.otherAllergies = const [],
    this.photoPath,
    this.onboardingCompleted = false,
  });

  final String id;
  final String email;
  final String firstName;
  final String middleName;
  final String lastName;

  /// 11 digits, e.g. 09171234567 (may be empty).
  final String contact;
  final String? sex;
  final DateTime? birthdate;
  final double? heightCm;

  /// Latest weight (weight history keeps the older ones).
  final double? weightKg;
  final double? activityFactor;
  final String? fitnessLevel;
  final String? equipment;
  final List<double> dumbbells;

  /// fixed or adjustable (DumbbellKinds); null without dumbbells.
  final String? dumbbellKind;

  /// Adjustable dumbbells: the plates owned.
  final List<Plate> plates;
  final int? daysPerWeek;
  final String? goal;
  final Set<String> painAreas;
  final Set<String> allergens;
  final List<OtherAllergy> otherAllergies;

  /// File inside the avatars folder, e.g. `<id>/photo-1734500000000.jpg`.
  final String? photoPath;

  /// False for an account whose sign-up answers never reached the server
  /// (e.g. the code was typed on another phone).
  final bool onboardingCompleted;

  String get fullName => [
    firstName.trim(),
    middleName.trim(),
    lastName.trim(),
  ].where((s) => s.isNotEmpty).join(' ');

  /// "JD" for Juan Dela Cruz (for the round picture without a photo).
  String get initials {
    final f = firstName.trim();
    final l = lastName.trim();
    final s = '${f.isEmpty ? '' : f[0]}${l.isEmpty ? '' : l[0]}';
    return s.isEmpty ? '?' : s.toUpperCase();
  }

  int? ageOn(DateTime today) =>
      birthdate == null ? null : PhDate.ageOn(birthdate!, today);

  /// SPEC formula 1, 1 decimal; null when height or weight is missing.
  double? get bmi {
    final h = heightCm;
    final w = weightKg;
    if (h == null || w == null) return null;
    return BodyMath.bmi(w, h);
  }

  // ------------------------------------------------ short texts for rows

  String get contactShown =>
      contact.isEmpty ? '' : ContactNumber.format(contact);

  /// "Male • 25 yrs old • 170 cm • 70 kg"
  String bioLine(DateTime today) {
    final age = ageOn(today);
    return [
      if (sex != null) labelOf(Sexes.all, sex),
      if (age != null) '$age yrs old',
      if (heightCm != null) '${BodyMath.trim1(heightCm!)} cm',
      if (weightKg != null) '${BodyMath.trim1(weightKg!)} kg',
    ].join(' • ');
  }

  String get equipmentLabel => equipment == Equipments.dumbbells
      ? 'Bodyweight + Dumbbells'
      : equipment == Equipments.bodyweight
      ? 'Bodyweight'
      : '';

  /// "Beginner • Bodyweight • 4 Days / Week"
  String get scheduleLine => [
    if (fitnessLevel != null) labelOf(FitnessLevels.all, fitnessLevel),
    if (equipment != null)
      equipment == Equipments.dumbbells ? 'Dumbbells' : 'Bodyweight',
    if (daysPerWeek != null) '$daysPerWeek Days / Week',
  ].join(' • ');

  String get dumbbellsLine => DumbbellPlates.ownedText(
    adjustable: dumbbellKind == DumbbellKinds.adjustable,
    weights: dumbbells,
    plates: plates,
  );

  /// "1 Pain area • 2 Allergies", or "None".
  String get conditionsLine {
    final pains = painAreas.length;
    final allergies = allergens.length + otherAllergies.length;
    if (pains == 0 && allergies == 0) return 'No pain areas • No allergies';
    return [
      pains == 0 ? 'No pain areas' : '$pains Pain area${pains == 1 ? '' : 's'}',
      allergies == 0
          ? 'No allergies'
          : '$allergies Allerg${allergies == 1 ? 'y' : 'ies'}',
    ].join(' • ');
  }

  /// A fresh set of answers to edit, filled from this profile.
  SignUpDraft toDraft() {
    final d = SignUpDraft()
      ..firstName = firstName
      ..middleName = middleName
      ..lastName = lastName
      ..contact = contactShown
      ..email = email
      ..sex = sex
      ..birthdate = birthdate
      ..heightUnit = 'cm'
      ..heightCmText = heightCm == null ? '' : BodyMath.trim1(heightCm!)
      ..weightText = weightKg == null ? '' : BodyMath.trim1(weightKg!)
      ..activityFactor = activityFactor
      ..fitnessLevel = fitnessLevel
      ..equipment = equipment
      ..dumbbellKind = dumbbellKind
      ..dumbbells = [...dumbbells]
      ..plates = [...plates]
      ..daysPerWeek = daysPerWeek
      ..goal = goal
      ..painAreas = {...painAreas}
      ..allergens = {...allergens}
      ..otherAllergies = [
        for (final o in otherAllergies) OtherAllergy(o.name, [...o.foods]),
      ];
    d.othersOn = d.otherAllergies.isNotEmpty;
    // Saved answers with no pain areas / allergies mean "None" was picked.
    if (onboardingCompleted) {
      d.noPain = painAreas.isEmpty;
      d.noAllergies = allergens.isEmpty && otherAllergies.isEmpty;
    }
    return d;
  }
}

/// Today's daily target, worked out by the database (SPEC 6b formulas 2-5).
class DailyTarget {
  const DailyTarget({
    required this.calories,
    required this.proteinG,
    required this.fatG,
    required this.carbsG,
    required this.goal,
  });

  final double calories;
  final double proteinG;
  final double fatG;
  final double carbsG;
  final String goal;
}
