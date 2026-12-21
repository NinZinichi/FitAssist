import '../../auth/domain/auth_repository.dart';
import '../../auth/domain/pin_lock.dart';
import '../../onboarding/domain/sign_up_flow.dart';
import '../../workout/domain/workout_controller.dart';

/// Deletes the signed-in account on the server, then everything this phone
/// keeps for it: the workout in progress, the PIN, an unfinished sign-up,
/// temporary photos and PDFs, and the sign-in (SPEC section 2). Throws
/// AuthFailure when the account was not deleted; then nothing on the phone
/// changes.
Future<void> deleteMyAccount({
  required String password,
  required AuthRepository auth,
  required PinLock pin,
  required SignUpFlow signUp,
  required WorkoutController workout,
  required Future<void> Function() clearFiles,
}) async {
  await auth.deleteAccount(password);
  // The account is gone: one part failing must not stop the others.
  for (final clear in [workout.quit, pin.forget, signUp.leave, clearFiles]) {
    try {
      await clear();
    } catch (_) {}
  }
  await auth.signOut(); // last: the workout is stored under the account's id
}
