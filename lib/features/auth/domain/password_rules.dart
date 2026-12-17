/// Password rules from SPEC section 2:
/// at least 8 characters, and at least 3 of these 4 kinds:
/// lowercase, uppercase, numbers, special characters.
/// (Supabase checks the 8 on the server; the "3 of 4" is checked here.)
class PasswordCheck {
  PasswordCheck(this.password);

  final String password;

  static const minLength = 8;

  /// Supabase cannot store passwords longer than 72 characters.
  static const maxLength = 72;

  bool get longEnough => password.length >= minLength;
  bool get notTooLong => password.length <= maxLength;
  bool get hasLower => RegExp('[a-z]').hasMatch(password);
  bool get hasUpper => RegExp('[A-Z]').hasMatch(password);
  bool get hasNumber => RegExp('[0-9]').hasMatch(password);
  bool get hasSpecial => RegExp('[^A-Za-z0-9]').hasMatch(password);

  /// How many of the 4 kinds the password has.
  int get kinds =>
      [hasLower, hasUpper, hasNumber, hasSpecial].where((k) => k).length;

  bool get hasThreeKinds => kinds >= 3;

  bool get isValid => longEnough && notTooLong && hasThreeKinds;

  /// 0-4 bars for the strength meter, counted like the mockup:
  /// 8+ characters, uppercase, number, special.
  int get strength =>
      [longEnough, hasUpper, hasNumber, hasSpecial].where((k) => k).length;

  /// Text for the strength meter.
  String get strengthLabel {
    if (password.isEmpty) return 'Empty';
    return const ['Weak', 'Weak', 'Fair', 'Good', 'Strong'][strength];
  }

  /// Error to show under the field, or null when the password is fine.
  String? get error {
    if (password.isEmpty) return 'Enter a password';
    if (!longEnough) return 'Use at least 8 characters';
    if (!notTooLong) return 'Use at most 72 characters';
    if (!hasThreeKinds) {
      return 'Use at least 3 kinds: lowercase, uppercase, numbers, special';
    }
    return null;
  }
}
