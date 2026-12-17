import 'package:fitassist/features/auth/domain/auth_repository.dart';

/// Pretend sign-in for tests: no server. The right code is 123456;
/// the only account is juan@test.local with password abcdeF1!.
class FakeAuthRepository extends AuthRepository {
  static const goodCode = '123456';
  static const email = 'juan@test.local';
  static const password = 'abcdeF1!';

  bool signedIn = false;
  bool resetting = false;
  bool emailConfirmed = true;
  bool isAdmin = false;
  SignUpDetails? lastSignUp;
  String? newPassword;
  int codesSent = 0;

  @override
  bool get isSignedIn => signedIn;

  /// Change to pretend a different account signed in.
  String userId = 'user-juan';

  @override
  String? get currentUserId => signedIn ? userId : null;
  @override
  String? get currentEmail => signedIn ? email : null;
  @override
  String? get currentFirstName => signedIn ? 'Juan' : null;
  @override
  bool get isResettingPassword => resetting;

  void _signInChecked() {
    if (isAdmin) throw const AuthFailure(AuthMessages.adminOnPhone);
    signedIn = true;
    notifyListeners();
  }

  @override
  Future<void> signUp(SignUpDetails details) async {
    if (details.email == email) {
      throw const AuthFailure(
        'An account with this email already exists. Log in instead.',
      );
    }
    lastSignUp = details;
    codesSent++;
  }

  @override
  Future<void> verifySignUpCode(String email, String code) async {
    if (code != goodCode) {
      throw const AuthFailure('That code is wrong or has expired.');
    }
    _signInChecked();
  }

  @override
  Future<void> resendSignUpCode(String email) async => codesSent++;

  @override
  Future<SignInResult> signIn(String email, String password) async {
    if (email != FakeAuthRepository.email ||
        password != FakeAuthRepository.password) {
      throw const AuthFailure('Wrong email or password.');
    }
    if (!emailConfirmed) {
      codesSent++;
      return SignInResult.needsCode;
    }
    _signInChecked();
    return SignInResult.signedIn;
  }

  @override
  Future<void> sendResetCode(String email) async => codesSent++;

  /// Like the old real version: announced a change even when the code was
  /// wrong. Used to check the screens survive that.
  bool noisy = false;

  @override
  Future<void> verifyResetCode(String email, String code) async {
    if (code != goodCode) {
      if (noisy) notifyListeners();
      throw const AuthFailure('That code is wrong or has expired.');
    }
    resetting = true;
    _signInChecked();
  }

  @override
  Future<void> setNewPassword(String password) async {
    newPassword = password;
    resetting = false;
    notifyListeners();
  }

  @override
  Future<void> cancelReset() async {
    resetting = false;
    await signOut();
  }

  int pinCodesSent = 0;

  @override
  Future<void> sendPinCode() async => pinCodesSent++;

  @override
  Future<void> verifyPinCode(String code) async {
    if (code != goodCode) {
      throw const AuthFailure('That code is wrong or has expired.');
    }
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
    notifyListeners();
  }
}
