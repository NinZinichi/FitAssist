/// Simple checks for the sign-up and log-in forms.
/// Each returns the error to show, or null when the value is fine.
abstract final class AuthValidators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// The database allows names up to 50 characters.
  static const nameMaxLength = 50;

  static String? requiredName(String value, String what) {
    final v = value.trim();
    if (v.isEmpty) return 'Enter your $what';
    if (v.length > nameMaxLength) return 'Use at most 50 characters';
    return null;
  }

  static String? optionalName(String value) {
    if (value.trim().length > nameMaxLength) return 'Use at most 50 characters';
    return null;
  }

  static String? email(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Enter your email';
    if (!_email.hasMatch(v)) return 'Enter a valid email, e.g. you@email.com';
    return null;
  }

  static String? confirmPassword(String password, String confirm) {
    if (confirm.isEmpty) return 'Enter the password again';
    if (password != confirm) return "Passwords don't match";
    return null;
  }

  static String? code(String value) {
    if (!RegExp(r'^\d{6}$').hasMatch(value)) {
      return 'Enter the 6-digit code from the email';
    }
    return null;
  }
}
