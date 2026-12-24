import 'package:flutter/foundation.dart';

/// A problem to show the user, already in plain words.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// What happened after "Log In".
enum SignInResult {
  /// Signed in.
  signedIn,

  /// The email was never confirmed: a new code was sent.
  needsCode,
}

/// Details typed on the Create Account screen.
class SignUpDetails {
  const SignUpDetails({
    required this.firstName,
    required this.middleName,
    required this.lastName,
    required this.contactNumber,
    required this.email,
    required this.password,
  });

  final String firstName;
  final String middleName;
  final String lastName;

  /// 11 digits, e.g. 09171234567.
  final String contactNumber;
  final String email;
  final String password;
}

/// Everything about signing up, in and out. Screens use only this, so tests
/// can use a pretend version without a real server.
/// Tells listeners (the screen map) when the user signs in or out.
abstract class AuthRepository extends ChangeNotifier {
  bool get isSignedIn;

  /// The signed-in account's id (null when signed out).
  String? get currentUserId;
  String? get currentEmail;
  String? get currentFirstName;

  /// True between a correct reset code and saving the new password.
  bool get isResettingPassword;

  /// Web Admin: true while a new admin must replace the default password
  /// (then [isResettingPassword] is true too).
  bool get isChoosingFirstPassword => false;

  /// Yes/no: does this email already have a confirmed account?
  /// Asked on the Create Account screen, before signing in.
  Future<bool> isEmailTaken(String email);

  /// Makes the account and emails a 6-digit code.
  Future<void> signUp(SignUpDetails details);

  /// Checks the sign-up code; signs the user in when it is right.
  Future<void> verifySignUpCode(String email, String code);

  /// Sends a new sign-up code.
  Future<void> resendSignUpCode(String email);

  Future<SignInResult> signIn(String email, String password);

  /// Emails a 6-digit code for a new password (if the account exists).
  Future<void> sendResetCode(String email);

  /// Checks the reset code; then the user must choose a new password.
  Future<void> verifyResetCode(String email, String code);

  /// Saves the new password after a correct reset code.
  Future<void> setNewPassword(String password);

  /// Leaves the new-password screen without saving.
  Future<void> cancelReset();

  /// Forgot PIN: emails a 6-digit code to the signed-in account.
  Future<void> sendPinCode();

  /// Checks the Forgot PIN code. Throws [AuthFailure] when it is wrong.
  Future<void> verifyPinCode(String code);

  /// Profile & Settings: checks [current] and saves [newPassword].
  /// A wrong current password throws [AuthMessages.wrongCurrentPassword].
  Future<void> changePassword(String current, String newPassword);

  /// Profile & Settings: asks to move the account to [newEmail]. Supabase
  /// emails a 6-digit code to the new address (and, when "secure email
  /// change" is on, another one to the current address). Nothing changes
  /// until the code is typed.
  Future<void> startEmailChange(String newEmail);

  /// Checks a code sent to [sentTo] for the email change. Returns true when
  /// the account now uses the new email; false when the other address's
  /// code is still needed.
  Future<bool> verifyEmailChange(String sentTo, String code);

  /// Sends the email-change codes again.
  Future<void> resendEmailChange(String newEmail);

  /// Profile & Settings: deletes the signed-in account with all its rows and
  /// photos (server). A wrong [password] throws and deletes nothing. The
  /// phone still has to be cleared after this (see deleteMyAccount).
  Future<void> deleteAccount(String password);

  /// Ends every other sign-in of this account; this one stays.
  Future<void> logOutOtherBrowsers();

  Future<void> signOut();
}

/// Shared text for problems.
abstract final class AuthMessages {
  static const adminOnPhone =
      'Admin accounts use the Web Admin, not the phone app.';
  static const notAdminOnWeb =
      'This account is not an admin. Please use the FitAssist phone app.';
  static const notConfirmedOnWeb =
      "This account's email isn't confirmed yet. Confirm it first.";
  static const noInternet = 'No internet connection. Check it and try again.';
  static const slowInternet =
      'Your connection is too slow right now. Check it and try again.';
  static const somethingWrong = 'Something went wrong. Please try again.';
  static const emailTaken =
      'An account with this email already exists. Log in instead.';
  static const wrongCurrentPassword = 'Your current password is wrong.';
  static const emailTakenForChange = 'Another account already uses this email.';

  @visibleForTesting
  static const all = [adminOnPhone, noInternet, somethingWrong];
}
