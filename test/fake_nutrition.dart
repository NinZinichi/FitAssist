import 'package:fitassist/core/utils/ph_date.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/nutrition/data/supabase_nutrition_repository.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_models.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_repository.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_rules.dart';
import 'package:fitassist/features/profile/domain/user_profile.dart';

/// Made-up TEST foods (not FNRI values), so tests never depend on the real
/// table. The rice copies A020's cup rule (129 kcal per 100 g, 1 cup =
/// 160 g = 206 kcal) to test formula 8.
abstract final class TestFoods {
  static const rice = Food(
    id: 1,
    fctId: 'A020',
    name: 'TEST Rice, well-milled, boiled',
    altName: 'TEST Kanin',
    kcal: 129,
    proteinG: 2,
    fatG: 0.5,
    carbsG: 28,
    fiberG: 0.5,
    sugarsG: null,
    sodiumMg: 2,
    cupGrams: 160,
  );

  /// Has no fiber or sugars value (they show "no data", never 0).
  static const chicken = Food(
    id: 2,
    name: 'TEST Chicken, fried',
    altName: 'TEST Pritong manok',
    kcal: 260,
    proteinG: 25,
    fatG: 15,
    carbsG: 6,
    sodiumMg: 400,
  );

  static const banana = Food(
    id: 3,
    name: 'TEST Banana, ripe',
    altName: 'TEST Saging',
    kcal: 90,
    proteinG: 1,
    fatG: 0.3,
    carbsG: 23,
    fiberG: 2.6,
    sugarsG: 12,
    sodiumMg: 1,
  );

  /// Has made-up allergen tags (not in [all], so other tests do not change).
  static const custard = Food(
    id: 4,
    name: 'TEST Custard, baked',
    altName: 'TEST Leche flan',
    kcal: 150,
    proteinG: 5,
    fatG: 6,
    carbsG: 20,
    allergens: FoodAllergens(
      contains: ['eggs', 'dairy'],
      mayContain: ['soy_gluten'],
    ),
  );

  /// Has a usual portion and another size (not in [all]).
  static const egg = Food(
    id: 5,
    fctId: 'TEST1',
    name: 'TEST Boiled egg',
    altName: 'TEST Itlog, nilaga',
    fnriName: 'TEST Egg, chicken, ckd',
    kcal: 150,
    proteinG: 12,
    fatG: 10,
    carbsG: 1,
    portionGrams: 60,
    portionName: '1 piece',
    morePortions: [Portion('1 slice', 13.3)],
  );

  static const all = [rice, chicken, banana];
}

/// Made-up TEST dishes (not real meals): 1 serving each.
abstract final class TestDishes {
  /// 200 g serving, 80 kcal / 100 g: 160 kcal a serving. No allergens.
  static const soup = Dish(
    id: 1,
    name: 'TEST Chicken soup',
    altName: 'TEST Tinola',
    servingGrams: 200,
    per100: Nutrients(kcal: 80, proteinG: 6, carbsG: 5, fatG: 4),
  );

  /// 100 g serving, 300 kcal. Contains eggs.
  static const omelet = Dish(
    id: 2,
    name: 'TEST Omelet',
    altName: 'TEST Torta',
    servingGrams: 100,
    per100: Nutrients(kcal: 300, proteinG: 12, carbsG: 2, fatG: 25),
    allergens: FoodAllergens(contains: ['eggs']),
  );

  /// 100 g serving, 1,500 kcal: too much for most days left. May contain
  /// peanuts.
  static const feast = Dish(
    id: 3,
    name: 'TEST Feast',
    altName: 'TEST Handaan',
    servingGrams: 100,
    per100: Nutrients(kcal: 1500, proteinG: 50, carbsG: 150, fatG: 70),
    allergens: FoodAllergens(mayContain: ['peanuts']),
  );

  static const all = [soup, omelet, feast];
}

/// A pretend food server that follows the database's rules: snapshot of
/// the food's values, formula 6 totals, rice cups (formula 8), no future
/// date, no date before sign-up, edits change only the amount and date,
/// a deleted food's logs keep their copies.
class FakeNutritionRepository implements NutritionRepository {
  FakeNutritionRepository({
    List<Food>? foods,
    List<Dish>? dishes,
    this.firstDay,
    DateTime Function()? now,
  }) : foods = [...(foods ?? TestFoods.all)],
       dishes = [...(dishes ?? TestDishes.all)],
       now = now ?? DateTime.now;

  final List<Food> foods;
  final List<Dish> dishes;
  final logs = <FoodLog>[];
  final targets = <DateTime, DailyTarget>{};
  DateTime? firstDay;
  final DateTime Function() now;
  final calls = <String>[];

  /// Set to make every call fail with no internet.
  bool offline = false;
  int _nextId = 1;

  DateTime get _today => PhDate.today(now());

  void _check(String call) {
    calls.add(call);
    if (offline) throw const AuthFailure(AuthMessages.noInternet);
  }

  /// Adds a log straight into the pretend database (test set-up).
  FoodLog seed(
    Food food,
    DateTime date, {
    double? grams,
    double? cups,
    Meal? meal = Meal.lunch,
    int minute = 0,
  }) {
    final g = cups != null ? cups * food.cupGrams! : grams!;
    final log = FoodLog(
      id: _nextId++,
      date: date,
      foodId: food.id,
      foodName: food.name,
      foodAltName: food.altName,
      grams: g,
      cups: cups,
      cupGrams: food.cupGrams,
      per100: food.per100,
      totals: food.per100.scaled(g),
      meal: meal,
      eatenMinute: minute,
    );
    logs.add(log);
    return log;
  }

  /// The admin deletes a food: its logs keep their copies.
  void removeFood(int foodId) {
    foods.removeWhere((f) => f.id == foodId);
    for (var i = 0; i < logs.length; i++) {
      final l = logs[i];
      if (l.foodId == foodId) logs[i] = _copy(l, foodId: null);
    }
  }

  @override
  Future<List<Food>> searchFoods(String query) async {
    _check('search');
    final q = query.trim().toLowerCase();
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    bool has(Food f, String w) =>
        f.name.toLowerCase().contains(w) ||
        (f.altName ?? '').toLowerCase().contains(w);
    int rank(Food f) {
      final n = f.name.toLowerCase(), a = (f.altName ?? '').toLowerCase();
      if (n == q || n.startsWith('$q,') || a == q || a.startsWith('$q,')) {
        return 0;
      }
      if (n.startsWith(q) || a.startsWith(q)) return 1;
      return 2;
    }

    final found = foods.where((f) => words.every((w) => has(f, w))).toList()
      ..sort((x, y) {
        final r = rank(x).compareTo(rank(y));
        return r != 0 ? r : x.name.compareTo(y.name);
      });
    return found.take(30).toList();
  }

  @override
  Future<List<Dish>> searchDishes(String query) async {
    _check('searchDishes');
    final words = query.trim().toLowerCase().split(RegExp(r'\s+'));
    return [
      for (final d in dishes)
        if (words.every(
          (w) => '${d.name}\n${d.altName ?? ''}'.toLowerCase().contains(w),
        ))
          d,
    ];
  }

  @override
  Future<List<Food>> recentFoods() async {
    _check('recent');
    final seen = <int>{};
    final out = <Food>[];
    for (final l in logs.reversed) {
      final id = l.foodId;
      if (id == null || !seen.add(id)) continue;
      final f = foods.where((f) => f.id == id);
      if (f.isNotEmpty) out.add(f.first);
      if (out.length == 10) break;
    }
    return out;
  }

  @override
  Future<FoodAllergens> foodAllergens(int foodId) async {
    _check('allergens');
    for (final f in foods) {
      if (f.id == foodId) return f.allergens;
    }
    return FoodAllergens.none;
  }

  @override
  Future<DateTime?> firstLogDay() async {
    _check('firstDay');
    return firstDay;
  }

  @override
  Future<List<FoodLog>> logsBetween(DateTime from, DateTime to) async {
    _check('logs');
    return [
      for (final l in logs)
        if (!l.date.isBefore(from) && !l.date.isAfter(to)) l,
    ]..sort((a, b) {
      // Same order as the database: date, time eaten, then when added.
      final d = a.date.compareTo(b.date);
      if (d != 0) return d;
      final t = a.eatenMinute.compareTo(b.eatenMinute);
      return t != 0 ? t : a.id.compareTo(b.id);
    });
  }

  @override
  Future<Map<DateTime, DailyTarget>> targetsBetween(
    DateTime from,
    DateTime to,
  ) async {
    _check('targets');
    return {
      for (final e in targets.entries)
        if (!e.key.isBefore(from) && !e.key.isAfter(to)) e.key: e.value,
    };
  }

  void _checkTime(DateTime date, int minute) {
    if (NutritionRules.timeIsLater(date, minute, now())) {
      throw const AuthFailure(MealMessages.laterTime);
    }
  }

  void _checkDate(DateTime date) {
    if (date.isAfter(_today)) throw const AuthFailure(MealMessages.future);
    final first = firstDay;
    if (first != null && date.isBefore(first)) {
      throw const AuthFailure(MealMessages.beforeSignUp);
    }
  }

  @override
  Future<FoodLog> addLog({
    required int foodId,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
    double? grams,
    double? cups,
  }) async {
    _check('add');
    _checkDate(date);
    _checkTime(date, eatenMinute);
    final found = foods.where((f) => f.id == foodId);
    if (found.isEmpty) throw const AuthFailure(MealMessages.foodGone);
    final food = found.first;
    if (cups != null && food.cupGrams == null) {
      throw const AuthFailure(MealMessages.noCups);
    }
    return seed(
      food,
      date,
      grams: grams,
      cups: cups,
      meal: meal,
      minute: eatenMinute,
    );
  }

  @override
  Future<void> addLogs({
    required List<FoodAmount> foods,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
  }) async {
    _check('addAll');
    _checkDate(date);
    _checkTime(date, eatenMinute);
    // Like one insert: every food is checked before any is saved.
    final found = [
      for (final a in foods)
        (this.foods.where((f) => f.id == a.foodId).firstOrNull, a),
    ];
    if (found.any((x) => x.$1 == null)) {
      throw const AuthFailure(MealMessages.foodGone);
    }
    for (final (food, a) in found) {
      seed(
        food!,
        date,
        grams: a.grams,
        cups: a.cups,
        meal: meal,
        minute: eatenMinute,
      );
    }
  }

  @override
  Future<FoodLog> updateLog({
    required int id,
    required DateTime date,
    required int eatenMinute,
    Meal? meal,
    double? grams,
    double? cups,
    double? servings,
  }) async {
    _check('update');
    final i = logs.indexWhere((l) => l.id == id);
    if (i < 0) throw const AuthFailure(AuthMessages.somethingWrong);
    _checkDate(date);
    final old = logs[i];
    if (date != old.date || eatenMinute != old.eatenMinute) {
      _checkTime(date, eatenMinute);
    }
    final double g;
    if (old.isDish) {
      // A dish log is counted in servings of its saved serving grams.
      g = (servings ?? old.servings!) * old.servingGrams!;
    } else if (cups != null) {
      if (old.cupGrams == null) throw const AuthFailure(MealMessages.noCups);
      g = cups * old.cupGrams!;
    } else {
      g = grams!;
    }
    final updated = FoodLog(
      id: old.id,
      date: date,
      foodId: old.foodId,
      foodName: old.foodName,
      foodAltName: old.foodAltName,
      grams: g,
      cups: cups,
      cupGrams: old.cupGrams,
      per100: old.per100,
      totals: old.per100.scaled(g),
      meal: meal ?? old.meal,
      eatenMinute: eatenMinute,
      dishId: old.dishId,
      servings: old.isDish ? (servings ?? old.servings) : null,
      servingGrams: old.servingGrams,
    );
    logs[i] = updated;
    return updated;
  }

  @override
  Future<void> deleteLog(int id) async {
    _check('delete');
    logs.removeWhere((l) => l.id == id);
  }

  @override
  Future<FoodAllergens> dishAllergens(int dishId) async {
    _check('dishAllergens');
    for (final d in dishes) {
      if (d.id == dishId) return d.allergens;
    }
    return FoodAllergens.none;
  }

  /// Adds a dish log straight into the pretend database (test set-up).
  FoodLog seedDish(
    Dish dish,
    DateTime date, {
    double servings = 1,
    Meal meal = Meal.lunch,
    int minute = 0,
  }) {
    final g = servings * dish.servingGrams;
    final log = FoodLog(
      id: _nextId++,
      date: date,
      foodId: null,
      foodName: dish.name,
      foodAltName: dish.altName,
      grams: g,
      per100: dish.per100,
      totals: dish.per100.scaled(g),
      meal: meal,
      eatenMinute: minute,
      dishId: dish.id,
      servings: servings,
      servingGrams: dish.servingGrams,
    );
    logs.add(log);
    return log;
  }

  @override
  Future<FoodLog> addDishLog({
    required int dishId,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
    required double servings,
  }) async {
    _check('addDish');
    _checkDate(date);
    _checkTime(date, eatenMinute);
    final found = dishes.where((d) => d.id == dishId);
    if (found.isEmpty) throw const AuthFailure(MealMessages.dishGone);
    return seedDish(
      found.first,
      date,
      servings: servings,
      meal: meal,
      minute: eatenMinute,
    );
  }

  static FoodLog _copy(FoodLog l, {int? foodId}) => FoodLog(
    id: l.id,
    date: l.date,
    foodId: foodId,
    foodName: l.foodName,
    foodAltName: l.foodAltName,
    grams: l.grams,
    cups: l.cups,
    cupGrams: l.cupGrams,
    per100: l.per100,
    totals: l.totals,
    meal: l.meal,
    eatenMinute: l.eatenMinute,
    dishId: l.dishId,
    servings: l.servings,
    servingGrams: l.servingGrams,
  );
}
