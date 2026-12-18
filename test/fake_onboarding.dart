import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/onboarding/domain/onboarding_repository.dart';
import 'package:fitassist/features/onboarding/domain/sign_up_draft.dart';

/// Pretend onboarding server for tests.
class FakeOnboardingRepository implements OnboardingRepository {
  /// What was saved (null until a save works).
  Map<String, dynamic>? saved;
  int saveTries = 0;

  /// Set to make saving fail (e.g. no internet).
  bool failSave = false;

  static const foods = [
    FoodChoice(id: 1, name: 'Sesame seeds, dried', altName: 'Linga'),
    FoodChoice(id: 2, name: 'Sesame oil'),
    FoodChoice(id: 3, name: 'Rice, well-milled, boiled', altName: 'Kanin'),
  ];

  @override
  Future<void> saveAnswers(SignUpDraft draft) async {
    saveTries++;
    if (failSave) throw const AuthFailure(AuthMessages.noInternet);
    saved = draft.toJson();
  }

  @override
  Future<List<FoodChoice>> searchFoods(String query) async {
    final q = query.trim().toLowerCase();
    if (q.length < 2) return const [];
    return [
      for (final f in foods)
        if (f.label.toLowerCase().contains(q)) f,
    ];
  }
}

/// Pretend locked storage for the sign-up answers.
class MemoryDraftStore implements DraftStore {
  String? json;

  @override
  Future<String?> read() async => json;

  @override
  Future<void> write(String value) async => json = value;

  @override
  Future<void> delete() async => json = null;
}
