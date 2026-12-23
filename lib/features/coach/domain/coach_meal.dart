/// A meal the AI coach suggests (SPEC section 8). Gemini picked the foods; the
/// server checked them and worked out every number (formula 6).
class CoachMeal {
  const CoachMeal({
    required this.name,
    required this.items,
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  });

  final String name;
  final List<CoachMealItem> items;
  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;

  /// The meals of an answer; anything that can't be read is left out.
  static List<CoachMeal> listFrom(Object? data) {
    if (data is! List) return const [];
    final meals = <CoachMeal>[];
    for (final m in data) {
      try {
        final r = m as Map;
        final meal = CoachMeal(
          name: r['name'] as String,
          items: [
            for (final i in r['items'] as List) CoachMealItem.from(i as Map),
          ],
          kcal: _num(r['kcal']),
          proteinG: _num(r['protein_g']),
          carbsG: _num(r['carbs_g']),
          fatG: _num(r['fat_g']),
        );
        if (meal.items.isNotEmpty) meals.add(meal);
      } on TypeError {
        continue;
      }
    }
    return meals;
  }

  static double _num(Object? v) => (v as num).toDouble();
}

/// One food of a coach's meal: [count] of its usual portion.
class CoachMealItem {
  const CoachMealItem({
    required this.foodId,
    required this.name,
    this.altName,
    required this.count,
    required this.portionName,
    required this.grams,
    this.cups,
    required this.kcal,
  });

  factory CoachMealItem.from(Map<dynamic, dynamic> r) => CoachMealItem(
    foodId: (r['food_id'] as num).toInt(),
    name: r['name'] as String,
    altName: r['alt_name'] as String?,
    count: CoachMeal._num(r['count']),
    portionName: r['portion_name'] as String,
    grams: CoachMeal._num(r['grams']),
    cups: (r['cups'] as num?)?.toDouble(),
    kcal: CoachMeal._num(r['kcal']),
  );

  final int foodId;
  final String name;
  final String? altName;
  final double count;

  /// "1 cup", "1 piece", "1 serving".
  final String portionName;
  final double grams;

  /// Only rice is logged in cups; null = log the grams.
  final double? cups;
  final double kcal;

  String get displayName => altName ?? name;
}
