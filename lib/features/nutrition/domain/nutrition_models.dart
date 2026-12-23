import '../../profile/domain/user_profile.dart';

/// A size of a food users can tap: "1 piece" = 60 g.
class Portion {
  const Portion(this.name, this.grams);
  final String name;
  final double grams;

  @override
  bool operator ==(Object other) =>
      other is Portion && other.name == name && other.grams == grams;

  @override
  int get hashCode => Object.hash(name, grams);

  /// Rows of foods.more_portions: [{"name": "1 matchbox", "grams": 30}].
  static List<Portion> listFrom(Object? json) => [
    for (final p in (json as List?) ?? const [])
      Portion((p as Map)['name'] as String, (p['grams'] as num).toDouble()),
  ];
}

/// One food from the FNRI table (values per 100 g of the part you eat).
/// Fiber, sugars and sodium can be empty (a "-" in the FNRI files): they
/// stay null, never 0 (SPEC section 5).
class Food {
  const Food({
    required this.id,
    this.fctId,
    required this.name,
    this.altName,
    this.group,
    required this.kcal,
    required this.proteinG,
    required this.fatG,
    required this.carbsG,
    this.fiberG,
    this.sugarsG,
    this.sodiumMg,
    this.cupGrams,
    this.portionGrams,
    this.portionName,
    this.morePortions = const [],
    this.fnriName,
    this.allergens = FoodAllergens.none,
  });

  final int id;
  final String? fctId;
  final String name;

  /// Filipino name.
  final String? altName;
  final String? group;

  // Per 100 g.
  final double kcal;
  final double proteinG;
  final double fatG;
  final double carbsG;
  final double? fiberG;
  final double? sugarsG;
  final double? sodiumMg;

  /// Grams in one cup; only white rice A020 has one (formula 8).
  final double? cupGrams;

  /// Allergen tags (food_allergens; SPEC section 5).
  final FoodAllergens allergens;

  bool get usesCups => cupGrams != null;

  /// The usual portion, e.g. 60 g = "1 piece"; empty = none known.
  final double? portionGrams;
  final String? portionName;

  /// Other sizes, e.g. 1 matchbox = 30 g.
  final List<Portion> morePortions;

  /// FNRI's own name, when users see an everyday name instead.
  final String? fnriName;

  /// The big name: Filipino when the food has one (Allen, 2026-12-22).
  String get displayName => altName ?? name;

  /// The small name under it.
  String? get smallName => altName == null ? null : name;

  /// The sizes to tap, the usual one first; empty = log it in grams.
  List<Portion> get portions => [
    if (cupGrams != null)
      Portion('1 cup', cupGrams!)
    else if (portionGrams != null)
      Portion(portionName ?? '1 portion', portionGrams!),
    ...morePortions,
  ];

  Nutrients get per100 => Nutrients(
    kcal: kcal,
    proteinG: proteinG,
    carbsG: carbsG,
    fatG: fatG,
    fiberG: fiberG,
    sugarsG: sugarsG,
    sodiumMg: sodiumMg,
  );
}

/// Calories and nutrients, for 100 g or for an amount eaten.
class Nutrients {
  const Nutrients({
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    this.fiberG,
    this.sugarsG,
    this.sodiumMg,
  });

  static const zero = Nutrients(kcal: 0, proteinG: 0, carbsG: 0, fatG: 0);

  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double? fiberG;
  final double? sugarsG;
  final double? sodiumMg;

  /// Formula 6 (SPEC 6b): value per 100 g × grams ÷ 100. Empty stays empty.
  Nutrients scaled(double grams) {
    double? s(double? v) => v == null ? null : v * grams / 100;
    return Nutrients(
      kcal: kcal * grams / 100,
      proteinG: proteinG * grams / 100,
      carbsG: carbsG * grams / 100,
      fatG: fatG * grams / 100,
      fiberG: s(fiberG),
      sugarsG: s(sugarsG),
      sodiumMg: s(sodiumMg),
    );
  }
}

/// One saved food log. The food's name and per-100 g values are copies
/// made by the database when it was logged (snapshot); the totals were
/// worked out by the database (formula 6).
class FoodLog {
  const FoodLog({
    required this.id,
    required this.date,
    required this.foodId,
    required this.foodName,
    this.foodAltName,
    required this.grams,
    this.cups,
    this.cupGrams,
    required this.per100,
    required this.totals,
    this.meal,
    this.eatenMinute = 0,
    this.dishId,
    this.servings,
    this.servingGrams,
  });

  final int id;

  /// Philippine date.
  final DateTime date;

  /// A dish log (step 2.7l): the dish (empty when it was deleted later),
  /// the servings eaten and the grams of one serving copied when it was
  /// logged. [grams] = servings × serving grams.
  final int? dishId;
  final double? servings;
  final double? servingGrams;

  /// Empty when the food was deleted from the list later; the log keeps
  /// its copies.
  final int? foodId;
  final String foodName;
  final String? foodAltName;
  final double grams;

  /// Set when the log was entered in cups (rice A020).
  final double? cups;

  /// The cup weight copied when it was logged (null: grams only).
  final double? cupGrams;
  final Nutrients per100;
  final Nutrients totals;

  /// Breakfast, lunch, dinner or snack (step 2.7e); empty on logs made
  /// before meals existed.
  final Meal? meal;

  /// Philippine clock time eaten, as minutes after midnight (0 to 1439).
  final int eatenMinute;

  /// The name shown on food log rows: the Filipino name when the food has
  /// one (Allen, 2026-12-19), otherwise the English name.
  String get displayName => foodAltName ?? foodName;

  /// Logged from Recommended Meals, in servings.
  bool get isDish => servingGrams != null;

  /// The food (or dish) is no longer in the list; the log keeps its copies.
  bool get foodRemoved => isDish ? dishId == null : foodId == null;
  bool get canUseCups => cupGrams != null;
}

/// What one day adds up to (kcal and the three macros: every food has
/// them, so the totals are always complete).
class DayTotal {
  const DayTotal({
    required this.date,
    this.kcal = 0,
    this.proteinG = 0,
    this.carbsG = 0,
    this.fatG = 0,
    this.count = 0,
  });

  final DateTime date;
  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;

  /// Number of foods logged that day.
  final int count;

  bool get hasLogs => count > 0;
}

/// Chart and View Log periods.
enum Period { day, week, month }

/// A period's days with their totals, and the targets saved for them.
class PeriodData {
  const PeriodData({
    required this.period,
    required this.from,
    required this.to,
    required this.days,
    required this.logs,
    this.targets = const {},
  });

  final Period period;
  final DateTime from;
  final DateTime to;

  /// Every day from [from] to [to], in order (empty days have 0).
  final List<DayTotal> days;
  final List<FoodLog> logs;

  /// Daily targets saved for these days (a day the app was not opened has
  /// none). Keyed by date.
  final Map<DateTime, DailyTarget> targets;

  int get loggedDays => days.where((d) => d.hasLogs).length;

  /// Average kcal over the days that have food logged (empty days do not
  /// pull it down; Allen, 2026-12-19). 0 when nothing is logged.
  double get averageKcal {
    final logged = days.where((d) => d.hasLogs).toList();
    if (logged.isEmpty) return 0;
    return logged.fold<double>(0, (s, d) => s + d.kcal) / logged.length;
  }
}

/// A food's allergen tags (table food_allergens), as allergen codes
/// (seafood, eggs, dairy, peanuts, soy_gluten) in the app's list order.
/// No tag does not mean "safe", only that none is known (SPEC section 5).
class FoodAllergens {
  const FoodAllergens({this.contains = const [], this.mayContain = const []});

  static const none = FoodAllergens();

  /// The group or the name says it: "Contains" pill.
  final List<String> contains;

  /// Usually has it, recipes differ: "May contain" pill.
  final List<String> mayContain;

  bool get isEmpty => contains.isEmpty && mayContain.isEmpty;
}

/// The meal a food was eaten at (step 2.7e, Allen, 2026-12-19).
enum Meal {
  breakfast('Breakfast'),
  lunch('Lunch'),
  dinner('Dinner'),
  snack('Snack');

  const Meal(this.label);
  final String label;

  /// The database value (breakfast, lunch, dinner, snack).
  String get code => name;

  static Meal? fromCode(String? code) {
    for (final m in values) {
      if (m.code == code) return m;
    }
    return null;
  }

  /// The meal picked for you by the clock (minutes after midnight):
  /// 4:00-10:59 am breakfast, 11:00 am-3:59 pm lunch, 4:00-5:59 pm snack,
  /// 6:00 pm-3:59 am dinner.
  static Meal forMinute(int minute) {
    if (minute >= 4 * 60 && minute < 11 * 60) return breakfast;
    if (minute >= 11 * 60 && minute < 16 * 60) return lunch;
    if (minute >= 16 * 60 && minute < 18 * 60) return snack;
    return dinner;
  }
}

/// A new log opened from the search: the food and the meal picked there.
class NewFoodLog {
  const NewFoodLog(this.food, this.meal);
  final Food food;
  final Meal meal;
}

/// A recommended meal (step 2.7l, Allen, 2026-12-20): made by the admin from
/// FNRI foods (its recipe is one serving). The database works out its
/// values per 100 g, a serving's grams and its allergens from the recipe.
class Dish {
  const Dish({
    required this.id,
    required this.name,
    this.altName,
    required this.servingGrams,
    required this.per100,
    this.allergens = FoodAllergens.none,
  });

  final int id;
  final String name;

  /// Filipino name.
  final String? altName;

  /// Grams in one serving (the recipe's grams added up).
  final double servingGrams;
  final Nutrients per100;
  final FoodAllergens allergens;

  /// Filipino name when there is one, like food log rows.
  String get displayName => altName ?? name;

  /// One serving (formula 6 on the serving's grams).
  Nutrients get perServing => per100.scaled(servingGrams);
}

/// A new log opened from Recommended Meals or the food search: the dish and
/// the meal picked by the clock (in the search the user can change it).
class NewDishLog {
  const NewDishLog(this.dish, this.meal);
  final Dish dish;
  final Meal meal;
}

/// Protein, carbs and fat (rule 3 of Recommended Meals).
enum Macro {
  protein('Protein'),
  carbs('Carbs'),
  fat('Fat');

  const Macro(this.label);
  final String label;

  /// This nutrient's grams in [n].
  double of(Nutrients n) => switch (this) {
    protein => n.proteinG,
    carbs => n.carbsG,
    fat => n.fatG,
  };
}
