/// Philippine mobile numbers: 11 digits starting with 09,
/// shown as 09XX-XXX-XXXX (like the mockup), saved as the 11 digits only.
abstract final class ContactNumber {
  static final _valid = RegExp(r'^09\d{9}$');

  /// Only the digits, e.g. "0917-123-4567" -> "09171234567".
  static String digits(String input) => input.replaceAll(RegExp(r'\D'), '');

  static bool isValid(String input) => _valid.hasMatch(digits(input));

  /// "09171234567" -> "0917-123-4567" (also for partly typed numbers).
  static String format(String input) {
    final d = digits(input);
    final cut = d.length > 11 ? d.substring(0, 11) : d;
    if (cut.length <= 4) return cut;
    if (cut.length <= 7) return '${cut.substring(0, 4)}-${cut.substring(4)}';
    return '${cut.substring(0, 4)}-${cut.substring(4, 7)}-${cut.substring(7)}';
  }

  /// Error to show under the field, or null when the number is fine.
  static String? error(String input) {
    if (digits(input).isEmpty) return 'Enter your mobile number';
    if (!isValid(input)) return 'Use an 11-digit number starting with 09';
    return null;
  }
}
