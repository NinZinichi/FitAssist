/// Height, weight and BMI (SPEC section 3 and 6b formula 1).
/// Limits match the database: height 100-250 cm, weight 25-300 kg,
/// both saved with one decimal.
abstract final class BodyMath {
  static const minHeightCm = 100.0;
  static const maxHeightCm = 250.0;
  static const minWeightKg = 25.0;
  static const maxWeightKg = 300.0;
  static const cmPerInch = 2.54;

  /// Rounds to 1 decimal, halves away from zero (like the database's
  /// round()). The first step removes tiny computer leftovers such as
  /// 24.249999999 for 24.25.
  static double round1(double x) {
    final clean = (x * 1e6).round() / 1e6;
    return (clean * 10).round() / 10;
  }

  /// 5 ft 7 in -> 170.2 cm.
  static double cmFromFeetInches(int feet, num inches) =>
      round1((feet * 12 + inches) * cmPerInch);

  /// 170.2 cm -> (5, 7): nearest whole inch.
  static (int, int) feetInchesFromCm(double cm) {
    final totalInches = (cm / cmPerInch).round();
    return (totalInches ~/ 12, totalInches % 12);
  }

  static bool heightOk(double? cm) =>
      cm != null && cm >= minHeightCm && cm <= maxHeightCm;

  static bool weightOk(double? kg) =>
      kg != null && kg >= minWeightKg && kg <= maxWeightKg;

  /// Formula 1: BMI = kg / m², shown with 1 decimal.
  static double bmi(double weightKg, double heightCm) {
    final m = heightCm / 100;
    return round1(weightKg / (m * m));
  }

  /// WHO Asia-Pacific groups (SPEC section 3), same as the database's
  /// bmi_category().
  static String bmiCategory(double bmi) {
    if (bmi < 18.5) return 'Underweight';
    if (bmi < 23.0) return 'Normal Weight';
    if (bmi < 25.0) return 'Overweight';
    return 'Obese';
  }

  /// "170", "170.5" (no ".0").
  static String trim1(double x) {
    final r = round1(x);
    return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString();
  }
}
