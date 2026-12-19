import 'package:fitassist/core/utils/ph_date.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/nutrition/data/supabase_nutrition_repository.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_models.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_repository.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_rules.dart';
import 'package:fitassist/features/profile/domain/user_profile.dart';

/// Made-up TEST foods (not FNRI values), so tests never depend on the real
/// table. The rice copies A020's cup rule (129 kcal per 100 g, 1 cup =
/// 155.04 g = 200 kcal) to test formula 8.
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
    cupGrams: 155.04,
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

  static const all = [rice, chicken, banana];
}

/// A pretend food server that follows the database's rules: snapshot of
/// the food's values, formula 6 totals, rice cups (formula 8), no future
/// date, no date before sign-up, edits change only the amount and date,
/// a deleted food's logs keep their copies.
class FakeNutritionRepository implements NutritionRepository {
  FakeNutritionRepository({
    List<Food>? foods,
    this.firstDay,
    DateTime Function()? now,
  }) : foods = [...(foods ?? TestFoods.all)],
       now = now ?? DateTime.now;

  final List<Food> foods;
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
  Future<FoodLog> updateLog({
    required int id,
    required DateTime date,
    required int eatenMinute,
    Meal? meal,
    double? grams,
    double? cups,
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
    if (cups != null) {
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
    );
    logs[i] = updated;
    return updated;
  }

  @override
  Future<void> deleteLog(int id) async {
    _check('delete');
    logs.removeWhere((l) => l.id == id);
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
  );
}
