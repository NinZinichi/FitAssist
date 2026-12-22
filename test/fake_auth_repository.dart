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

  /// True: pretend to be the Web Admin's sign-in (admins only).
  bool webAdmin = false;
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
  String? get currentEmail => signedIn ? (signedInEmail ?? email) : null;

  /// The email of the signed-in account when it is not Juan's (after a
  /// sign-up code).
  String? signedInEmail;
  @override
  String? get currentFirstName => signedIn ? 'Juan' : null;
  @override
  bool get isResettingPassword => resetting;

  /// Web Admin: a new admin who still has the default password.
  bool defaultPassword = false;
  @override
  bool get isChoosingFirstPassword => resetting && defaultPassword;

  void _signInChecked() {
    if (webAdmin && !isAdmin) {
      resetting = false;
      throw const AuthFailure(AuthMessages.notAdminOnWeb);
    }
    if (isAdmin && !webAdmin) {
      throw const AuthFailure(AuthMessages.adminOnPhone);
    }
    if (defaultPassword) resetting = true;
    signedIn = true;
    notifyListeners();
  }

  /// Emails that already have an account (taken on the Create Account
  /// screen). Add one to pretend someone took it while the user was
  /// answering questions.
  final takenEmails = {email};

  /// Set to make the email check fail with no internet.
  bool offline = false;
  int emailChecks = 0;

  @override
  Future<bool> isEmailTaken(String email) async {
    emailChecks++;
    if (offline) throw const AuthFailure(AuthMessages.noInternet);
    return email.trim() == FakeAuthRepository.email;
  }

  /// The email the last sign-up used (signed in with it after the code).
  String? signUpEmail;

  @override
  Future<void> signUp(SignUpDetails details) async {
    if (takenEmails.contains(details.email.trim())) {
      throw const AuthFailure(
        'An account with this email already exists. Log in instead.',
      );
    }
    lastSignUp = details;
    signUpEmail = details.email.trim();
    codesSent++;
  }

  @override
  Future<void> verifySignUpCode(String email, String code) async {
    if (code != goodCode) {
      throw const AuthFailure('That code is wrong or has expired.');
    }
    if (email.trim() != FakeAuthRepository.email) {
      signedInEmail = email.trim();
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
    defaultPassword = false;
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

  /// The password now in use (changes with Change Password).
  String currentPassword = password;
  String? changedPassword;

  @override
  Future<void> changePassword(String current, String newPassword) async {
    if (current != currentPassword) {
      throw const AuthFailure(AuthMessages.wrongCurrentPassword);
    }
    currentPassword = newPassword;
    changedPassword = newPassword;
  }

  /// Email change: the new address gets [goodCode]. With [secureEmailChange]
  /// the current address must also confirm (its code is [oldEmailCode]).
  bool secureEmailChange = false;
  static const oldEmailCode = '654321';
  String? pendingEmail;
  bool _newConfirmed = false;
  bool _oldConfirmed = false;
  int emailChangeCodesSent = 0;

  @override
  Future<void> startEmailChange(String newEmail) async {
    pendingEmail = newEmail.trim();
    _newConfirmed = false;
    _oldConfirmed = false;
    emailChangeCodesSent++;
  }

  @override
  Future<bool> verifyEmailChange(String sentTo, String code) async {
    final toNew = sentTo.trim() == pendingEmail;
    if (toNew && code == goodCode) {
      _newConfirmed = true;
    } else if (!toNew && code == oldEmailCode && secureEmailChange) {
      _oldConfirmed = true;
    } else {
      throw const AuthFailure('That code is wrong or has expired.');
    }
    if (_newConfirmed && (!secureEmailChange || _oldConfirmed)) {
      signedInEmail = pendingEmail;
      pendingEmail = null;
      notifyListeners();
      return true;
    }
    return false;
  }

  @override
  Future<void> resendEmailChange(String newEmail) async =>
      emailChangeCodesSent++;

  /// Set to make deleting fail with this message.
  String? deleteFails;
  bool deleted = false;

  @override
  Future<void> deleteAccount(String password) async {
    if (deleteFails != null) throw AuthFailure(deleteFails!);
    if (password != currentPassword) {
      throw const AuthFailure('Your password is wrong.');
    }
    deleted = true;
  }

  /// How often the other browsers were logged out; set [logOutFails] to fail.
  int othersLoggedOut = 0;
  bool logOutFails = false;

  @override
  Future<void> logOutOtherBrowsers() async {
    if (logOutFails) throw const AuthFailure(AuthMessages.noInternet);
    othersLoggedOut++;
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
    signedInEmail = null;
    notifyListeners();
  }
}
