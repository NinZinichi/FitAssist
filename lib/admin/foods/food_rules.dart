import 'dart:math' as math;

/// Checks for the food form. All values are per 100 g. The database refuses
/// the same impossible values.
abstract final class FoodRules {
  /// "357", "8.3", "0.25"; '' for no value.
  static String text(double? v) {
    if (v == null) return '';
    return v
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  static String? name(String value, {bool required = true}) {
    final t = value.trim();
    if (t.isEmpty) return required ? 'Enter a name' : null;
    return t.length > 150 ? 'Use at most 150 letters' : null;
  }

  /// The number typed; null when the box is empty or not a number.
  static double? number(String value) {
    final t = value.trim();
    return RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t) ? double.parse(t) : null;
  }

  /// What is wrong with the number typed, or null.
  static String? amount(
    String value, {
    required double max,
    bool required = false,
    bool aboveZero = false,
  }) {
    if (value.trim().isEmpty) return required ? 'Enter a number' : null;
    final n = number(value);
    if (n == null) return 'Use a number like 12 or 12.5';
    if (aboveZero && n == 0) return 'Must be above 0';
    return n > max ? 'At most ${text(max)}' : null;
  }

  /// Protein + carbs + fat cannot weigh more than the food itself. 5 g of
  /// room for rounding (the highest FNRI food is 102.1 g).
  static String? total(double protein, double carbs, double fat) {
    final sum = protein + carbs + fat;
    // 0.001: adding decimals can leave a tiny extra.
    return sum > 105.001
        ? 'Protein, carbs and fat add up to ${text(sum)} g. '
              '100 g of food cannot hold that much.'
        : null;
  }

  /// Things that look like a typing mistake but can be right.
  static List<String> warnings({
    double? kcal,
    double? protein,
    double? carbs,
    double? fat,
    double? fiber,
    double? sugars,
  }) {
    final out = <String>[];
    if (kcal != null && protein != null && carbs != null && fat != null) {
      final sum = 4 * protein + 4 * carbs + 9 * fat;
      if ((kcal - sum).abs() > math.max(20, kcal * 0.2)) {
        out.add(
          'The protein, carbs and fat give about ${sum.round()} kcal, '
          'not ${text(kcal)}. Check for a typing mistake.',
        );
      }
    }
    if (carbs != null) {
      if (sugars != null && sugars > carbs) {
        out.add('Sugars are higher than the total carbs.');
      }
      if (fiber != null && fiber > carbs) {
        out.add('Fiber is higher than the total carbs.');
      }
    }
    return out;
  }
}
