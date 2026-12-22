import '../../../core/utils/dumbbell_plates.dart';
import '../../../core/utils/ph_date.dart';
import 'body_math.dart';
import 'onboarding_options.dart';

/// A food from the food list (for "foods to avoid").
class FoodChoice {
  const FoodChoice({required this.id, required this.name, this.altName});

  final int id;
  final String name;

  /// Filipino name (may be empty).
  final String? altName;

  /// "Rice, well-milled, boiled (Kanin)".
  String get label =>
      altName == null || altName!.isEmpty ? name : '$name ($altName)';

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'alt': altName};

  static FoodChoice fromJson(Map<String, dynamic> j) => FoodChoice(
    id: (j['id'] as num).toInt(),
    name: j['name'] as String,
    altName: j['alt'] as String?,
  );

  @override
  bool operator ==(Object other) => other is FoodChoice && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A typed ("Others") allergy and the foods to avoid picked for it.
class OtherAllergy {
  OtherAllergy(this.name, [List<FoodChoice>? foods]) : foods = foods ?? [];

  final String name;
  final List<FoodChoice> foods;

  Map<String, dynamic> toJson() => {
    'name': name,
    'foods': [for (final f in foods) f.toJson()],
  };

  static OtherAllergy fromJson(Map<String, dynamic> j) =>
      OtherAllergy(j['name'] as String, [
        for (final f in (j['foods'] as List? ?? const []))
          FoodChoice.fromJson((f as Map).cast<String, dynamic>()),
      ]);
}

/// Everything typed during sign-up (Create Account + onboarding), kept on
/// the phone until it is saved to the new account.
class SignUpDraft {
  SignUpDraft();

  /// 1 = Create Account, 2-6 = onboarding questions, 7 = summary.
  static const lastStep = 7;
  int step = 1;

  /// True after Finish: the account was made and the email code was sent.
  bool codeSent = false;

  // Step 1: Create Account
  String firstName = '';
  String middleName = '';
  String lastName = '';

  /// As shown in the box, e.g. 0917-123-4567.
  String contact = '';
  String email = '';
  String password = '';
  String confirmPassword = '';

  // Step 2: Physical Characteristics
  String? sex;
  DateTime? birthdate;

  /// 'cm' or 'ft'.
  String heightUnit = 'cm';
  String heightCmText = '';
  String feetText = '';
  String inchesText = '';
  String weightText = '';

  // Step 3
  double? activityFactor;

  // Step 4
  String? fitnessLevel;
  String? equipment;

  /// Fixed or adjustable dumbbells (DumbbellKinds); null = not chosen.
  String? dumbbellKind;
  List<double> dumbbells = [];

  /// Adjustable dumbbells: the plates owned (only plates count).
  List<Plate> plates = [];
  int? daysPerWeek;

  // Step 5
  Set<String> painAreas = {};
  bool noPain = false;
  Set<String> allergens = {};
  bool othersOn = false;
  List<OtherAllergy> otherAllergies = [];
  bool noAllergies = false;

  // Step 6
  String? goal;

  /// Height in cm from whichever boxes are used (1 decimal), or null.
  double? get heightCm {
    if (heightUnit == 'cm') {
      final v = double.tryParse(heightCmText.trim());
      return v == null ? null : BodyMath.round1(v);
    }
    final ft = int.tryParse(feetText.trim());
    final inches = inchesText.trim().isEmpty
        ? 0
        : int.tryParse(inchesText.trim());
    if (ft == null || inches == null || inches < 0 || inches > 11) {
      return null;
    }
    return BodyMath.cmFromFeetInches(ft, inches);
  }

  double? get weightKg {
    final v = double.tryParse(weightText.trim());
    return v == null ? null : BodyMath.round1(v);
  }

  /// BMI when height and weight are both allowed, else null.
  double? get bmi {
    final h = heightCm;
    final w = weightKg;
    if (!BodyMath.heightOk(h) || !BodyMath.weightOk(w)) return null;
    return BodyMath.bmi(w!, h!);
  }

  String get fullName => [
    firstName.trim(),
    middleName.trim(),
    lastName.trim(),
  ].where((s) => s.isNotEmpty).join(' ');

  bool get hasAnything =>
      step > 1 ||
      [
        firstName,
        middleName,
        lastName,
        contact,
        email,
        password,
      ].any((s) => s.trim().isNotEmpty);

  // ---------- what is still missing, per step ----------

  String? get heightProblem {
    if (heightUnit == 'cm' && heightCmText.trim().isEmpty) {
      return 'Enter your height';
    }
    if (heightUnit == 'ft' && feetText.trim().isEmpty) {
      return 'Enter your height';
    }
    final h = heightCm;
    if (h == null) return 'Height is not a valid number';
    if (!BodyMath.heightOk(h)) {
      return heightUnit == 'cm'
          ? 'Height must be 100 to 250 cm'
          : 'Height must be 3 ft 4 in to 8 ft 2 in';
    }
    return null;
  }

  String? get weightProblem {
    if (weightText.trim().isEmpty) return 'Enter your weight';
    final w = weightKg;
    if (w == null) return 'Weight is not a valid number';
    if (!BodyMath.weightOk(w)) return 'Weight must be 25 to 300 kg';
    return null;
  }

  String? birthdateProblem(DateTime today) {
    final b = birthdate;
    if (b == null) return 'Choose your birthdate';
    if (b.isBefore(PhDate.earliestBirthdate)) return 'Birthdate is not valid';
    if (!PhDate.isAdult(b, today)) return 'You must be 18 or older';
    return null;
  }

  String? get othersProblem {
    if (othersOn && otherAllergies.isEmpty) {
      return 'Type your other allergy and tap Add, or unselect Others';
    }
    return null;
  }

  /// The first thing missing on [s] (2-6), or null when the step is done.
  String? problemOn(int s, DateTime today) {
    switch (s) {
      case 2:
        if (sex == null) return 'Choose Male or Female';
        return birthdateProblem(today) ?? heightProblem ?? weightProblem;
      case 3:
        if (activityFactor == null) return 'Choose your activity level';
      case 4:
        if (fitnessLevel == null) return 'Choose your fitness level';
        if (equipment == null) return 'Choose your workout equipment';
        if (equipment == Equipments.dumbbells) {
          // No choice yet counts as fixed dumbbells.
          if (dumbbellKind != DumbbellKinds.adjustable && dumbbells.isEmpty) {
            return 'Pick at least one dumbbell weight you own';
          }
          if (dumbbellKind == DumbbellKinds.adjustable) {
            final p = DumbbellPlates.problem(plates);
            if (p != null) return p;
          }
        }
        if (daysPerWeek == null) return 'Choose how many days a week';
      case 5:
        if (painAreas.isEmpty && !noPain) {
          return 'Pick your pain areas, or None';
        }
        if (allergens.isEmpty && otherAllergies.isEmpty && !noAllergies) {
          if (!othersOn) return 'Pick your allergies, or None';
        }
        return othersProblem;
      case 6:
        if (goal == null) return 'Choose your goal';
    }
    return null;
  }

  // ---------- phone storage ----------

  Map<String, dynamic> toJson() => {
    'v': 1,
    'step': step,
    'codeSent': codeSent,
    'firstName': firstName,
    'middleName': middleName,
    'lastName': lastName,
    'contact': contact,
    'email': email,
    'password': password,
    'confirmPassword': confirmPassword,
    'sex': sex,
    'birthdate': birthdate == null ? null : PhDate.toDb(birthdate!),
    'heightUnit': heightUnit,
    'heightCm': heightCmText,
    'feet': feetText,
    'inches': inchesText,
    'weight': weightText,
    'activity': activityFactor,
    'level': fitnessLevel,
    'equipment': equipment,
    'dumbbellKind': dumbbellKind,
    'dumbbells': dumbbells,
    'plates': [for (final p in plates) p.toJson()],
    'days': daysPerWeek,
    'pain': painAreas.toList(),
    'noPain': noPain,
    'allergens': allergens.toList(),
    'othersOn': othersOn,
    'others': [for (final o in otherAllergies) o.toJson()],
    'noAllergies': noAllergies,
    'goal': goal,
  };

  static SignUpDraft fromJson(Map<String, dynamic> j) {
    final d = SignUpDraft();
    d.step = ((j['step'] as num?)?.toInt() ?? 1).clamp(1, lastStep);
    d.codeSent = j['codeSent'] == true;
    d.firstName = j['firstName'] as String? ?? '';
    d.middleName = j['middleName'] as String? ?? '';
    d.lastName = j['lastName'] as String? ?? '';
    d.contact = j['contact'] as String? ?? '';
    d.email = j['email'] as String? ?? '';
    d.password = j['password'] as String? ?? '';
    d.confirmPassword = j['confirmPassword'] as String? ?? '';
    d.sex = j['sex'] as String?;
    final b = j['birthdate'] as String?;
    d.birthdate = b == null ? null : PhDate.fromDb(b);
    d.heightUnit = j['heightUnit'] == 'ft' ? 'ft' : 'cm';
    d.heightCmText = j['heightCm'] as String? ?? '';
    d.feetText = j['feet'] as String? ?? '';
    d.inchesText = j['inches'] as String? ?? '';
    d.weightText = j['weight'] as String? ?? '';
    d.activityFactor = (j['activity'] as num?)?.toDouble();
    d.fitnessLevel = j['level'] as String?;
    d.equipment = j['equipment'] as String?;
    d.dumbbellKind = j['dumbbellKind'] as String?;
    d.dumbbells = [
      for (final w in (j['dumbbells'] as List? ?? const []))
        (w as num).toDouble(),
    ];
    d.plates = [
      for (final p in (j['plates'] as List? ?? const []))
        Plate.fromJson((p as Map).cast<String, Object?>()),
    ];
    d.daysPerWeek = (j['days'] as num?)?.toInt();
    // Only areas still on the list (an older draft may have a removed one).
    final pains = (j['pain'] as List? ?? const []).toSet();
    d.painAreas = {
      for (final p in PainAreas.all)
        if (pains.contains(p.value)) p.value,
    };
    d.noPain = j['noPain'] == true;
    d.allergens = {...(j['allergens'] as List? ?? const []).cast<String>()};
    d.othersOn = j['othersOn'] == true;
    d.otherAllergies = [
      for (final o in (j['others'] as List? ?? const []))
        OtherAllergy.fromJson((o as Map).cast<String, dynamic>()),
    ];
    d.noAllergies = j['noAllergies'] == true;
    d.goal = j['goal'] as String?;
    return d;
  }
}
