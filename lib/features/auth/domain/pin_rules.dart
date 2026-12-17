/// The PIN rules from SPEC section 2, in one place.
abstract final class PinRules {
  /// A PIN is exactly 6 digits.
  static const length = 6;

  /// Wrong tries 1 to 4 just say "Wrong PIN".
  static const freeTries = 4;

  /// The 5th, 6th and 7th wrong PIN start these waits.
  static const waits = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 5),
  ];

  /// The 8th wrong PIN locks it (unlock only with the email code).
  static const lockAt = 8;

  /// Away from the app this long or longer: ask for the PIN again.
  static const awayLimit = Duration(minutes: 5);

  static final _sixDigits = RegExp(r'^\d{6}$');

  static bool isValid(String pin) => _sixDigits.hasMatch(pin);

  /// The wait after the [wrongCount]-th wrong PIN in a row, or null.
  static Duration? waitAfter(int wrongCount) {
    final i = wrongCount - freeTries - 1;
    return i >= 0 && i < waits.length ? waits[i] : null;
  }

  /// True when the [wrongCount]-th wrong PIN in a row locks the PIN.
  static bool locksAfter(int wrongCount) => wrongCount >= lockAt;
}
