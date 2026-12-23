import '../../profile/domain/user_profile.dart';
import 'nutrition_models.dart';

/// Talking to the server about foods and the food log. Screens use only
/// this, so tests can use a pretend version. Every method throws an
/// AuthFailure with plain words when it fails.
///
/// Users never send nutrient values: they send a food, an amount and a
/// date; the database copies the food's values and works out the totals.
abstract class NutritionRepository {
  /// Up to 30 foods whose English or Filipino name has every word of
  /// [query] (`search_foods()`); best matches first.
  Future<List<Food>> searchFoods(String query);

  /// Up to 10 of the admin's dishes whose name has every word of [query]
  /// (`search_dishes()`). Also dishes with the user's allergies and above
  /// the calories left: the screen marks allergies, like for foods.
  Future<List<Dish>> searchDishes(String query);

  /// The user's last 10 different foods logged, newest first.
  Future<List<Food>> recentFoods();

  /// One food's allergen tags (table food_allergens), for editing a log.
  Future<FoodAllergens> foodAllergens(int foodId);

  /// The first day food can be logged: the Philippine date of sign-up.
  Future<DateTime?> firstLogDay();

  /// Food logs from [from] to [to] (Philippine dates, both included).
  Future<List<FoodLog>> logsBetween(DateTime from, DateTime to);

  /// Daily targets saved from [from] to [to], keyed by date.
  Future<Map<DateTime, DailyTarget>> targetsBetween(DateTime from, DateTime to);

  /// Logs [food] on [date]: [grams], or [cups] for a food with a cup
  /// weight (the database works out the grams).
  Future<FoodLog> addLog({
    required int foodId,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
    double? grams,
    double? cups,
  });

  /// Logs several foods as one meal on [date] (a meal from the AI coach):
  /// all of them, or none when one is refused.
  Future<void> addLogs({
    required List<FoodAmount> foods,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
  });

  /// Changes a log's amount, date, time and meal only (to use another food, delete it
  /// and log again). Sending [grams] for a cup log makes it a grams log.
  /// A dish log sends [servings] (the database works out the grams).
  Future<FoodLog> updateLog({
    required int id,
    required DateTime date,
    required int eatenMinute,
    Meal? meal,
    double? grams,
    double? cups,
    double? servings,
  });

  /// One dish's allergens (from its ingredients), for editing a dish log.
  Future<FoodAllergens> dishAllergens(int dishId);

  /// Logs [servings] of a dish; the database copies the dish's values and
  /// works out the grams (servings × one serving's grams).
  Future<FoodLog> addDishLog({
    required int dishId,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
    required double servings,
  });

  Future<void> deleteLog(int id);
}
