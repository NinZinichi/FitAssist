import 'sign_up_draft.dart';

/// Talking to the server about onboarding. Screens use only this, so tests
/// can use a pretend version.
abstract class OnboardingRepository {
  /// Saves every answer to the signed-in account in one go (all or nothing).
  /// Throws an AuthFailure with plain words when it fails.
  Future<void> saveAnswers(SignUpDraft draft);

  /// Food list search by English or Filipino name (2+ letters, max 30).
  /// Works before signing in.
  Future<List<FoodChoice>> searchFoods(String query);
}

/// Where the sign-up answers wait on the phone (locked storage).
abstract class DraftStore {
  Future<String?> read();
  Future<void> write(String json);
  Future<void> delete();
}
