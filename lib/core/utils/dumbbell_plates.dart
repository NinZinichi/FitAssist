/// Adjustable dumbbells (Allen, 2026-12-19): the user lists their plates
/// (size and how many pieces). Only plates count, not the handle.
///
/// One dumbbell = the same plates on both ends, so
///   dumbbell weight = 2 × (plates on one end).
/// Example: 2 kg + 1.25 kg on each end -> 2 × 3.25 = 6.5 kg.
///
/// The user has 2 handles. An exercise with 2 dumbbells loads 4 ends, so
/// each plate size can be used at most pieces ÷ 4 times per end; with
/// 1 dumbbell, pieces ÷ 2 times per end.
library;

/// One plate size the user owns.
class Plate {
  const Plate(this.kg, this.count);

  final double kg;

  /// How many pieces of this size.
  final int count;

  Map<String, Object?> toJson() => {'kg': kg, 'count': count};

  static Plate fromJson(Map<String, Object?> j) =>
      Plate((j['kg'] as num).toDouble(), (j['count'] as num).toInt());

  @override
  bool operator ==(Object other) =>
      other is Plate && other.kg == kg && other.count == count;

  @override
  int get hashCode => Object.hash(kg, count);
}

/// Limits, the same as the database rule dumbbell_plates_ok().
abstract final class PlateLimits {
  static const minKg = 0.25;
  static const maxKg = 50.0;
  static const maxCount = 40;
  static const maxSizes = 10;

  /// Plate sizes offered as quick picks (kg). Users can add others.
  static const quickPicks = [0.5, 1.0, 1.25, 1.5, 2.0, 2.5, 5.0];

  /// Pieces added when a plate size is first picked: 4 = one on each end
  /// of both dumbbells.
  static const startCount = 4;
}

abstract final class DumbbellPlates {
  static int _cents(double kg) => (kg * 100).round();

  /// Every weight one dumbbell can be (kg), lightest first, with the
  /// plates on one end (heaviest first) for each. Uses the fewest plates;
  /// on a tie, the heavier plates.
  static Map<double, List<double>> options(List<Plate> plates, int dumbbells) {
    final ends = 2 * (dumbbells < 1 ? 1 : dumbbells);
    final sizes = [...plates]..sort((a, b) => b.kg.compareTo(a.kg));
    // Sum on one end (in 0.01 kg) -> plates on that end.
    var best = <int, List<double>>{0: const []};
    for (final p in sizes) {
      final limit = p.count ~/ ends;
      if (limit == 0) continue;
      final next = <int, List<double>>{...best};
      for (final e in best.entries) {
        for (var n = 1; n <= limit; n++) {
          final sum = e.key + n * _cents(p.kg);
          final combo = [...e.value, for (var i = 0; i < n; i++) p.kg];
          final old = next[sum];
          if (old == null || combo.length < old.length) next[sum] = combo;
        }
      }
      best = next;
    }
    final sums = best.keys.where((s) => s > 0).toList()..sort();
    return {for (final s in sums) (2 * s) / 100: best[s]!};
  }

  /// The weights alone, lightest first.
  static List<double> weights(List<Plate> plates, int dumbbells) =>
      options(plates, dumbbells).keys.toList();

  /// Plates on one end for [kg], or null when it can't be made.
  static List<double>? perEnd(List<Plate> plates, int dumbbells, double kg) =>
      options(plates, dumbbells)[kg];

  /// "2 kg + 1.25 kg"
  static String endText(List<double> perEnd) =>
      perEnd.map((w) => '${kg(w)} kg').join(' + ');

  /// "2 kg × 4, 1.25 kg × 4"
  static String listText(List<Plate> plates) =>
      ([...plates]..sort((a, b) => b.kg.compareTo(a.kg)))
          .map((p) => '${kg(p.kg)} kg × ${p.count}')
          .join(', ');

  /// What the user owns, for summaries: "5, 10 kg" (fixed) or
  /// "Adjustable: 2 kg × 4, 1.25 kg × 4".
  static String ownedText({
    required bool adjustable,
    required List<double> weights,
    required List<Plate> plates,
  }) {
    if (adjustable) return 'Adjustable: ${listText(plates)}';
    return '${weights.map(kg).join(', ')} kg';
  }

  /// The first problem with this plate list, or null when it is fine.
  static String? problem(List<Plate> plates) {
    if (plates.isEmpty) return 'Add the plates you own';
    if (plates.length > PlateLimits.maxSizes) {
      return 'You can list up to ${PlateLimits.maxSizes} plate sizes';
    }
    if (!plates.any((p) => p.count >= 4)) {
      return 'Add at least 4 plates of one size, so both dumbbells can be '
          'loaded (one plate on each end)';
    }
    return null;
  }

  /// 6.5 -> "6.5", 5.0 -> "5", 1.25 -> "1.25" (exact, no rounding).
  static String kg(double kg) {
    if (kg == kg.roundToDouble()) return kg.toStringAsFixed(0);
    return kg.toString();
  }
}
