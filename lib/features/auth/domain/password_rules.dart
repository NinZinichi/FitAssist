/// Password rules (SPEC section 2, changed 2026-12-17): only a "Strong"
/// password is allowed. Strong = all 5 rules:
/// at least 8 characters, a lowercase letter, an uppercase letter,
/// a number and a special character.
/// (Supabase also checks all of these on the server: dashboard setting.)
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

  /// Only the symbols Supabase counts, so the app and server agree
  /// (e.g. a space, ñ or ₱ is not a special character).
  bool get hasSpecial => password.split('').any(specialCharacters.contains);

  /// Supabase's list for "Lowercase, uppercase letters, digits and symbols".
  static const specialCharacters = r'''!@#$%^&*()_+-=[]{};'\:"|<>?,./`~''';

  /// How many of the 5 rules the password meets.
  int get rulesMet => [
    longEnough,
    hasLower,
    hasUpper,
    hasNumber,
    hasSpecial,
  ].where((k) => k).length;

  /// All 5 rules met.
  bool get isStrong => rulesMet == 5;

  bool get isValid => isStrong && notTooLong;

  /// 0-4 bars for the strength meter. All 4 bars only when Strong.
  /// Rules met: 0 → 0 bars, 1-2 → 1, 3 → 2, 4 → 3, 5 → 4.
  int get strength {
    final met = rulesMet;
    if (met == 0) return 0;
    if (met <= 2) return 1;
    return met - 1;
  }

  /// Text for the strength meter.
  String get strengthLabel {
    if (password.isEmpty) return 'Empty';
    return const ['Weak', 'Weak', 'Fair', 'Good', 'Strong'][strength];
  }

  /// Error to show under the field, or null when the password is fine.
  String? get error {
    if (password.isEmpty) return 'Enter a password';
    if (!notTooLong) return 'Use at most 72 characters';
    if (!isStrong) return 'Password must be Strong: meet every rule below';
    return null;
  }
}
