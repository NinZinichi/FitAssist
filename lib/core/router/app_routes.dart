/// Screen addresses inside the app.
abstract final class AppRoutes {
  // Signed out
  static const welcome = '/welcome';
  static const signUp = '/sign-up';
  static const logIn = '/log-in';
  static const verifyCode = '/verify-code';
  static const forgotPassword = '/forgot-password';

  // Right after a correct reset code
  static const newPassword = '/new-password';

  // Signed in
  static const home = '/home';

  // PIN
  static const pinCreate = '/pin-create';
  static const pinEnter = '/pin';
  static const pinCode = '/pin-code';
  static const pinNew = '/pin-new';

  // Web
  static const admin = '/admin';

  /// Screens for people who are not signed in.
  static const signedOut = {welcome, signUp, logIn, verifyCode, forgotPassword};
}
