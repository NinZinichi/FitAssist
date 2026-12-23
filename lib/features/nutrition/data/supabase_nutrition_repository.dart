import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/ph_date.dart';
import '../../auth/domain/auth_repository.dart';
import '../../onboarding/domain/onboarding_options.dart';
import '../../profile/domain/user_profile.dart';
import '../domain/nutrition_models.dart';
import '../domain/nutrition_rules.dart';
import '../domain/nutrition_repository.dart';

/// The real food and food log server calls (Supabase). The database's
/// rules (RLS) make sure only the signed-in user's logs are read or
/// changed, and its trigger copies the food's values (snapshot).
class SupabaseNutritionRepository implements NutritionRepository {
  SupabaseNutritionRepository(this._client);

  final SupabaseClient _client;

  static const _logColumns =
      'id, logged_date, food_id, food_name, food_alt_name, grams, cups, '
      'cup_grams_used, kcal_per_100, protein_per_100, carbs_per_100, '
      'fat_per_100, fiber_per_100, sugars_per_100, sodium_per_100, '
      'energy_kcal, protein_g, carbs_g, fat_g, fiber_g, sugars_g, sodium_mg, '
      'meal, eaten_time, dish_id, servings, serving_grams_used';

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const AuthFailure(AuthMessages.somethingWrong);
    return id;
  }

  @override
  Future<List<Food>> searchFoods(String query) => _run(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'search_foods',
      params: {'p_query': query},
    );
    return [for (final r in rows) foodFromRow((r as Map).cast())];
  });

  @override
  Future<List<Dish>> searchDishes(String query) => _run(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'search_dishes',
      params: {'p_query': query},
    );
    return [for (final r in rows) dishFromRow((r as Map).cast())];
  });

  @override
  Future<List<Food>> recentFoods() => _run(() async {
    final rows = await _client.rpc<List<dynamic>>('recent_foods');
    return [for (final r in rows) foodFromRow((r as Map).cast())];
  });

  @override
  Future<FoodAllergens> foodAllergens(int foodId) => _run(() async {
    final rows = await _client
        .from('food_allergens')
        .select('allergen, certainty')
        .eq('food_id', foodId);
    return allergensFromRows([for (final r in rows) r]);
  });

  /// Rows of food_allergens, in the app's allergy list order.
  static FoodAllergens allergensFromRows(List<Map<String, dynamic>> rows) {
    final order = [for (final c in Allergens.all) c.value];
    List<String> pick(String certainty) => [
      for (final code in order)
        if (rows.any(
          (r) => r['allergen'] == code && r['certainty'] == certainty,
        ))
          code,
    ];
    return FoodAllergens(
      contains: pick('contains'),
      mayContain: pick('may_contain'),
    );
  }

  @override
  Future<DateTime?> firstLogDay() => _run(() async {
    final p = await _client
        .from('profiles')
        .select('created_at')
        .eq('id', _uid)
        .maybeSingle();
    final at = p?['created_at'] as String?;
    return at == null ? null : PhDate.today(DateTime.parse(at));
  });

  @override
  Future<List<FoodLog>> logsBetween(DateTime from, DateTime to) =>
      _run(() async {
        final rows = await _client
            .from('food_logs')
            .select(_logColumns)
            .eq('user_id', _uid)
            .gte('logged_date', PhDate.toDb(from))
            .lte('logged_date', PhDate.toDb(to))
            .order('logged_date', ascending: true)
            .order('eaten_time', ascending: true)
            .order('created_at', ascending: true)
            .order('id', ascending: true);
        return [for (final r in rows) logFromRow(r)];
      });

  @override
  Future<Map<DateTime, DailyTarget>> targetsBetween(
    DateTime from,
    DateTime to,
  ) => _run(() async {
    final rows = await _client
        .from('daily_targets')
        .select('target_date, calories, protein_g, fat_g, carbs_g, goal')
        .eq('user_id', _uid)
        .gte('target_date', PhDate.toDb(from))
        .lte('target_date', PhDate.toDb(to))
        .order('target_date', ascending: true);
    return {
      for (final r in rows)
        PhDate.fromDb(r['target_date'] as String): DailyTarget(
          calories: _num(r['calories']),
          proteinG: _num(r['protein_g']),
          fatG: _num(r['fat_g']),
          carbsG: _num(r['carbs_g']),
          goal: r['goal'] as String,
        ),
    };
  });

  @override
  Future<FoodLog> addLog({
    required int foodId,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
    double? grams,
    double? cups,
  }) => _run(() async {
    final row = await _client
        .from('food_logs')
        .insert({
          'meal': meal.code,
          'eaten_time': NutritionRules.timeToDb(eatenMinute),
          'user_id': _uid,
          'food_id': foodId,
          'logged_date': PhDate.toDb(date),
          // In cups the database works out the grams (formula 8).
          if (cups != null) 'cups': cups else 'grams': grams,
        })
        .select(_logColumns)
        .single();
    return logFromRow(row);
  });

  @override
  Future<void> addLogs({
    required List<FoodAmount> foods,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
  }) => _run(() async {
    // One insert with every food: the database saves all rows or none.
    await _client.from('food_logs').insert([
      for (final f in foods)
        {
          'meal': meal.code,
          'eaten_time': NutritionRules.timeToDb(eatenMinute),
          'user_id': _uid,
          'food_id': f.foodId,
          'logged_date': PhDate.toDb(date),
          'cups': f.cups,
          'grams': f.cups == null ? f.grams : null,
        },
    ]);
  });

  @override
  Future<FoodLog> updateLog({
    required int id,
    required DateTime date,
    required int eatenMinute,
    Meal? meal,
    double? grams,
    double? cups,
    double? servings,
  }) => _run(() async {
    final row = await _client
        .from('food_logs')
        .update({
          'meal': ?meal?.code,
          'eaten_time': NutritionRules.timeToDb(eatenMinute),
          'logged_date': PhDate.toDb(date),
          if (servings != null)
            'servings': servings
          else if (cups != null)
            'cups': cups
          else ...{
            'grams': grams,
            'cups': null,
          },
        })
        .eq('id', id)
        .eq('user_id', _uid)
        .select(_logColumns)
        .single();
    return logFromRow(row);
  });

  @override
  Future<void> deleteLog(int id) => _run(() async {
    await _client.from('food_logs').delete().eq('id', id).eq('user_id', _uid);
  });

  @override
  Future<FoodAllergens> dishAllergens(int dishId) => _run(() async {
    Future<List<String>> codes(String certainty) async => _codes(
      await _client.rpc<dynamic>(
        'dish_allergen_codes',
        params: {'p_dish': dishId, 'p_certainty': certainty},
      ),
    );
    return FoodAllergens(
      contains: await codes('contains'),
      mayContain: await codes('may_contain'),
    );
  });

  @override
  Future<FoodLog> addDishLog({
    required int dishId,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
    required double servings,
  }) => _run(() async {
    final row = await _client
        .from('food_logs')
        .insert({
          'meal': meal.code,
          'eaten_time': NutritionRules.timeToDb(eatenMinute),
          'user_id': _uid,
          'dish_id': dishId,
          'logged_date': PhDate.toDb(date),
          // The database works out the grams (servings x one serving).
          'servings': servings,
        })
        .select(_logColumns)
        .single();
    return logFromRow(row);
  });

  static Dish dishFromRow(Map<String, dynamic> r) => Dish(
    id: (r['id'] as num).toInt(),
    name: r['name'] as String,
    altName: r['alt_name'] as String?,
    servingGrams: _num(r['serving_grams']),
    per100: Nutrients(
      kcal: _num(r['kcal_per_100']),
      proteinG: _num(r['protein_per_100']),
      carbsG: _num(r['carbs_per_100']),
      fatG: _num(r['fat_per_100']),
      fiberG: _opt(r['fiber_per_100']),
      sugarsG: _opt(r['sugars_per_100']),
      sodiumMg: _opt(r['sodium_per_100']),
    ),
    allergens: FoodAllergens(
      contains: _codes(r['contains_allergens']),
      mayContain: _codes(r['may_contain_allergens']),
    ),
  );

  static double _num(Object? v) => (v as num).toDouble();
  static double? _opt(Object? v) => (v as num?)?.toDouble();

  static List<String> _codes(Object? v) =>
      v == null ? const [] : [for (final c in v as List) c as String];

  static Food foodFromRow(Map<String, dynamic> r) => Food(
    id: (r['id'] as num).toInt(),
    fctId: r['fct_id'] as String?,
    name: r['name'] as String,
    altName: r['alt_name'] as String?,
    group: r['food_group'] as String?,
    kcal: _num(r['energy_kcal']),
    proteinG: _num(r['protein_g']),
    fatG: _num(r['fat_g']),
    carbsG: _num(r['carbs_g']),
    fiberG: _opt(r['fiber_g']),
    sugarsG: _opt(r['sugars_g']),
    sodiumMg: _opt(r['sodium_mg']),
    cupGrams: _opt(r['cup_grams']),
    portionGrams: _opt(r['portion_grams']),
    portionName: r['portion_name'] as String?,
    morePortions: Portion.listFrom(r['more_portions']),
    fnriName: r['fnri_name'] as String?,
    allergens: FoodAllergens(
      contains: _codes(r['contains_allergens']),
      mayContain: _codes(r['may_contain_allergens']),
    ),
  );

  static FoodLog logFromRow(Map<String, dynamic> r) => FoodLog(
    id: (r['id'] as num).toInt(),
    date: PhDate.fromDb(r['logged_date'] as String),
    foodId: (r['food_id'] as num?)?.toInt(),
    foodName: r['food_name'] as String,
    foodAltName: r['food_alt_name'] as String?,
    grams: _num(r['grams']),
    cups: _opt(r['cups']),
    cupGrams: _opt(r['cup_grams_used']),
    meal: Meal.fromCode(r['meal'] as String?),
    eatenMinute: NutritionRules.timeFromDb(r['eaten_time'] as String),
    dishId: (r['dish_id'] as num?)?.toInt(),
    servings: _opt(r['servings']),
    servingGrams: _opt(r['serving_grams_used']),
    per100: Nutrients(
      kcal: _num(r['kcal_per_100']),
      proteinG: _num(r['protein_per_100']),
      carbsG: _num(r['carbs_per_100']),
      fatG: _num(r['fat_per_100']),
      fiberG: _opt(r['fiber_per_100']),
      sugarsG: _opt(r['sugars_per_100']),
      sodiumMg: _opt(r['sodium_per_100']),
    ),
    totals: Nutrients(
      kcal: _num(r['energy_kcal']),
      proteinG: _num(r['protein_g']),
      carbsG: _num(r['carbs_g']),
      fatG: _num(r['fat_g']),
      fiberG: _opt(r['fiber_g']),
      sugarsG: _opt(r['sugars_g']),
      sodiumMg: _opt(r['sodium_mg']),
    ),
  );

  Future<T> _run<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AuthFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw AuthFailure(MealMessages.fromServer(e.message));
    } catch (e) {
      final text = e.toString().toLowerCase();
      if (text.contains('socket') ||
          text.contains('clientexception') ||
          text.contains('failed host lookup')) {
        throw const AuthFailure(AuthMessages.noInternet);
      }
      throw const AuthFailure(AuthMessages.somethingWrong);
    }
  }
}

/// Plain words for the database's food log refusals.
abstract final class MealMessages {
  static const future =
      'Food cannot be logged for a day that has not come yet.';
  static const beforeSignUp =
      'Food can be logged from the day you signed up onward.';
  static const noCups = 'This food is logged in grams only.';
  static const foodGone =
      'This food is no longer in the food list. Search for another one.';

  static const laterTime = 'The time eaten cannot be later than now.';
  static const noMeal = 'Pick a meal: Breakfast, Lunch, Dinner or Snack.';
  static const dishGone =
      'This meal is no longer in the list. Pick another one.';

  static String fromServer(String message) {
    if (message.contains('Dish not found')) return dishGone;
    if (message.contains('future date')) return future;
    if (message.contains('before the day you signed up')) return beforeSignUp;
    if (message.contains('cannot be logged in cups')) return noCups;
    if (message.contains('Food not found')) return foodGone;
    if (message.contains('later time')) return laterTime;
    if (message.contains('Pick a meal')) return noMeal;
    return AuthMessages.somethingWrong;
  }
}
