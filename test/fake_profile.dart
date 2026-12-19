import 'dart:typed_data';

import 'package:fitassist/core/utils/dumbbell_plates.dart';
import 'package:fitassist/core/utils/ph_date.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/onboarding/domain/sign_up_draft.dart';
import 'package:fitassist/features/profile/domain/profile_repository.dart';
import 'package:fitassist/features/profile/domain/user_profile.dart';

import 'fake_auth_repository.dart';

/// Pretend profile server for tests. Starts with Juan's made-up TEST
/// answers: the SPEC worked example (male, 25, 170 cm, 70 kg, 1.55,
/// fat loss -> 2,046 kcal). Targets use the SPEC 6b formulas.
class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository({UserProfile? profile, this.auth})
    : profile = profile ?? juan();

  final FakeAuthRepository? auth;
  UserProfile profile;
  double eaten = 0;
  final calls = <String>[];

  /// Set to make every call fail with no internet.
  bool offline = false;

  /// Saved photo files (path -> bytes).
  final files = <String, Uint8List>{};
  int _photoNo = 0;

  /// Weight saved per call to logWeight / saveBody.
  final weightsSaved = <double>[];

  static UserProfile juan({bool answered = true}) {
    final today = PhDate.today();
    final birth = PhDate.day(today.year - 25, 1, 1);
    if (!answered) {
      return const UserProfile(
        id: 'user-juan',
        email: FakeAuthRepository.email,
        firstName: 'Juan',
        lastName: 'Dela Cruz',
        contact: '09171234567',
      );
    }
    return UserProfile(
      id: 'user-juan',
      email: FakeAuthRepository.email,
      firstName: 'Juan',
      lastName: 'Dela Cruz',
      contact: '09171234567',
      sex: 'male',
      birthdate: birth,
      heightCm: 170,
      weightKg: 70,
      activityFactor: 1.55,
      fitnessLevel: 'beginner',
      equipment: 'bodyweight',
      daysPerWeek: 4,
      goal: 'fat_loss',
      onboardingCompleted: true,
    );
  }

  void _check(String call) {
    calls.add(call);
    if (offline) throw const AuthFailure(AuthMessages.noInternet);
  }

  UserProfile _copy({
    String? firstName,
    String? middleName,
    String? lastName,
    String? contact,
    String? sex,
    DateTime? birthdate,
    double? heightCm,
    double? weightKg,
    double? activityFactor,
    String? fitnessLevel,
    String? equipment,
    List<double>? dumbbells,
    String? dumbbellKind,
    bool clearKind = false,
    List<Plate>? plates,
    int? daysPerWeek,
    String? goal,
    Set<String>? painAreas,
    Set<String>? allergens,
    List<OtherAllergy>? otherAllergies,
    String? photoPath,
    bool clearPhoto = false,
    bool? onboardingCompleted,
  }) {
    final p = profile;
    return UserProfile(
      id: p.id,
      email: auth?.currentEmail ?? p.email,
      firstName: firstName ?? p.firstName,
      middleName: middleName ?? p.middleName,
      lastName: lastName ?? p.lastName,
      contact: contact ?? p.contact,
      sex: sex ?? p.sex,
      birthdate: birthdate ?? p.birthdate,
      heightCm: heightCm ?? p.heightCm,
      weightKg: weightKg ?? p.weightKg,
      activityFactor: activityFactor ?? p.activityFactor,
      fitnessLevel: fitnessLevel ?? p.fitnessLevel,
      equipment: equipment ?? p.equipment,
      dumbbells: dumbbells ?? p.dumbbells,
      dumbbellKind: clearKind ? null : (dumbbellKind ?? p.dumbbellKind),
      plates: plates ?? p.plates,
      daysPerWeek: daysPerWeek ?? p.daysPerWeek,
      goal: goal ?? p.goal,
      painAreas: painAreas ?? p.painAreas,
      allergens: allergens ?? p.allergens,
      otherAllergies: otherAllergies ?? p.otherAllergies,
      photoPath: clearPhoto ? null : (photoPath ?? p.photoPath),
      onboardingCompleted: onboardingCompleted ?? p.onboardingCompleted,
    );
  }

  @override
  Future<UserProfile> load() async {
    _check('load');
    profile = _copy();
    return profile;
  }

  /// SPEC 6b formulas 2-5 (same as the database).
  @override
  Future<DailyTarget?> todayTarget() async {
    _check('target');
    final p = profile;
    if (!p.onboardingCompleted) return null;
    final w = p.weightKg!;
    final age = p.ageOn(PhDate.today())!;
    final bmr =
        10 * w + 6.25 * p.heightCm! - 5 * age + (p.sex == 'male' ? 5 : -161);
    final tdee = bmr * p.activityFactor!;
    final bmi = p.bmi!;
    final adj = switch (p.goal) {
      'fat_loss' => bmi < 18.5 ? 0 : -500,
      'muscle_gain' => 250,
      _ => 0,
    };
    final kcal = (tdee + adj) < bmr ? bmr : tdee + adj;
    final gkg = p.goal == 'general_fitness' ? 1.2 : 1.6;
    final protein = gkg * w;
    final fat = kcal * 0.25 / 9;
    return DailyTarget(
      calories: kcal,
      proteinG: protein,
      fatG: fat,
      carbsG: (kcal - protein * 4 - fat * 9) / 4,
      goal: p.goal!,
    );
  }

  @override
  Future<double> eatenOn(DateTime today) async {
    _check('eaten');
    return eaten;
  }

  @override
  Future<void> saveAccount({
    required String firstName,
    required String middleName,
    required String lastName,
    required String contact,
  }) async {
    _check('saveAccount');
    profile = _copy(
      firstName: firstName.trim(),
      middleName: middleName.trim(),
      lastName: lastName.trim(),
      contact: contact,
    );
  }

  @override
  Future<void> saveBody({
    required String sex,
    required DateTime birthdate,
    required double heightCm,
    double? weightKg,
  }) async {
    _check('saveBody');
    if (weightKg != null) weightsSaved.add(weightKg);
    profile = _copy(
      sex: sex,
      birthdate: birthdate,
      heightCm: heightCm,
      weightKg: weightKg,
    );
  }

  @override
  Future<void> saveActivity(double factor) async {
    _check('saveActivity');
    profile = _copy(activityFactor: factor);
  }

  @override
  Future<void> saveFitness({
    required String level,
    required String equipment,
    required List<double> dumbbells,
    String? dumbbellKind,
    List<Plate> plates = const [],
    required int daysPerWeek,
  }) async {
    _check('saveFitness');
    final has = equipment == 'dumbbells';
    final adjustable = has && dumbbellKind == 'adjustable';
    profile = _copy(
      fitnessLevel: level,
      equipment: equipment,
      dumbbellKind: has ? (adjustable ? 'adjustable' : 'fixed') : null,
      clearKind: !has,
      plates: adjustable ? [...plates] : const [],
      dumbbells: has && !adjustable ? dumbbells : const [],
      daysPerWeek: daysPerWeek,
    );
  }

  @override
  Future<void> saveGoal(String goal) async {
    _check('saveGoal');
    profile = _copy(goal: goal);
  }

  @override
  Future<void> saveConditions(SignUpDraft d) async {
    _check('saveConditions');
    profile = _copy(
      painAreas: d.noPain ? {} : {...d.painAreas},
      allergens: d.noAllergies ? {} : {...d.allergens},
      otherAllergies: d.noAllergies ? [] : [...d.otherAllergies],
    );
  }

  @override
  Future<void> saveAllAnswers(SignUpDraft d) async {
    _check('saveAllAnswers');
    profile = _copy(
      sex: d.sex,
      birthdate: d.birthdate,
      heightCm: d.heightCm,
      weightKg: d.weightKg,
      activityFactor: d.activityFactor,
      fitnessLevel: d.fitnessLevel,
      equipment: d.equipment,
      dumbbells: d.dumbbells,
      dumbbellKind: d.dumbbellKind,
      plates: d.plates,
      daysPerWeek: d.daysPerWeek,
      goal: d.goal,
      painAreas: d.noPain ? {} : {...d.painAreas},
      allergens: d.noAllergies ? {} : {...d.allergens},
      otherAllergies: d.noAllergies ? [] : [...d.otherAllergies],
      onboardingCompleted: true,
    );
  }

  @override
  Future<void> logWeight(double kg) async {
    _check('logWeight');
    weightsSaved.add(kg);
    profile = _copy(weightKg: kg);
  }

  @override
  Future<String> uploadPhoto(Uint8List bytes, String extension) async {
    _check('uploadPhoto');
    final old = profile.photoPath;
    final path = '${profile.id}/photo-${++_photoNo}.$extension';
    files[path] = bytes;
    if (old != null) files.remove(old);
    profile = _copy(photoPath: path);
    return path;
  }

  @override
  Future<void> removePhoto() async {
    _check('removePhoto');
    final old = profile.photoPath;
    if (old != null) files.remove(old);
    profile = _copy(clearPhoto: true);
  }

  @override
  Future<Uint8List> downloadPhoto(String path) async {
    _check('downloadPhoto');
    final f = files[path];
    if (f == null) throw const AuthFailure(AuthMessages.somethingWrong);
    return f;
  }
}

/// A tiny real PNG (1 x 1 pixel) for photo tests.
final tinyPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0xF0,
  0x1F,
  0x00,
  0x05,
  0x00,
  0x01,
  0xFF,
  0x89,
  0x99,
  0x3D,
  0x1D,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);
