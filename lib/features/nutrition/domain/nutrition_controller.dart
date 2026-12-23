import 'package:flutter/foundation.dart';

import '../../../core/features.dart';
import '../../../core/utils/ph_date.dart';
import '../../auth/domain/auth_repository.dart';
import 'nutrition_models.dart';
import 'nutrition_repository.dart';
import 'nutrition_rules.dart';

/// Holds what Home's meal cards and the Meals tab show: this week's food
/// logs (which include today's) and the sign-up day. Every add, edit or
/// delete loads again and bumps [version], so open charts and lists know
/// to load again too. Forgets everything when a different account (or
/// nobody) is signed in.
class NutritionController extends ChangeNotifier {
  NutritionController({
    required this.repo,
    required this.auth,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now {
    auth.addListener(_authChanged);
    _userId = auth.currentUserId;
  }

  final NutritionRepository repo;
  final AuthRepository auth;

  /// The clock (tests use a pretend one).
  final DateTime Function() now;

  String? _userId;
  List<FoodLog> _weekLogs = const [];
  DateTime? _firstDay;
  bool _loaded = false;
  bool _loading = false;
  String? _error;
  int _loadNo = 0;
  int _version = 0;

  DateTime get today => PhDate.today(now());

  /// The Philippine clock time now, in minutes after midnight.
  int get nowMinute => NutritionRules.minuteOf(now());

  /// This week's logs (Sunday to Saturday).
  List<FoodLog> get weekLogs => _weekLogs;

  /// Sign-up day: food cannot be logged before it.
  DateTime? get firstDay => _firstDay;
  bool get loaded => _loaded;
  bool get loading => _loading;
  String? get error => _error;

  /// Goes up after every change to the food log.
  int get version => _version;

  List<FoodLog> get todayLogs => [
    for (final l in _weekLogs)
      if (NutritionRules.sameDay(l.date, today)) l,
  ];

  DayTotal get todayTotal =>
      NutritionRules.dayTotals(todayLogs, today, today).first;

  /// This week, Sunday to Saturday (days after today have 0).
  PeriodData get week =>
      NutritionRules.periodData(Period.week, today, _weekLogs);

  void _authChanged() {
    final id = auth.currentUserId;
    if (id == _userId) return;
    _userId = id;
    _loadNo++;
    _weekLogs = const [];
    _firstDay = null;
    _loaded = false;
    _loading = false;
    _error = null;
    _version++;
    notifyListeners();
  }

  /// Loads this week's logs (and the sign-up day) again.
  Future<void> refresh() async {
    if (auth.currentUserId == null) return;
    final no = ++_loadNo;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final (from, to) = NutritionRules.range(Period.week, today);
      final logs = await repo.logsBetween(from, to);
      final first = _firstDay ?? await repo.firstLogDay();
      if (no != _loadNo) return;
      _weekLogs = logs;
      _firstDay = first;
      _loaded = true;
    } on AuthFailure catch (e) {
      if (no == _loadNo) _error = e.message;
    } finally {
      if (no == _loadNo) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Logs and targets of one period (charts and View Log).
  Future<PeriodData> loadPeriod(Period period, DateTime anchor) async {
    final (from, to) = NutritionRules.range(period, anchor);
    final logs = await repo.logsBetween(from, to);
    final targets = await repo.targetsBetween(from, to);
    return NutritionRules.periodData(period, anchor, logs, targets: targets);
  }

  /// Foods and the admin's dishes with every word of [query] in their name.
  Future<({List<Dish> dishes, List<Food> foods})> search(String query) async {
    final q = query.trim();
    if (q.length < NutritionRules.searchMinLetters) {
      return (dishes: const <Dish>[], foods: const <Food>[]);
    }
    final cut = q.length > NutritionRules.searchMaxLetters
        ? q.substring(0, NutritionRules.searchMaxLetters)
        : q;
    final dishes = Features.dishes
        ? repo.searchDishes(cut)
        : Future.value(const <Dish>[]);
    final foods = repo.searchFoods(cut);
    // Not `(a, b).wait`: that would hide the AuthFailure's plain words.
    await Future.wait<Object>([dishes, foods]);
    return (dishes: await dishes, foods: await foods);
  }

  Future<List<Food>> recent() => repo.recentFoods();

  Future<FoodAllergens> allergensOf(int foodId) => repo.foodAllergens(foodId);

  Future<FoodLog> add({
    required Food food,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
    double? grams,
    double? cups,
  }) => _change(
    () => repo.addLog(
      foodId: food.id,
      date: date,
      meal: meal,
      eatenMinute: eatenMinute,
      grams: grams,
      cups: cups,
    ),
  );

  Future<FoodLog> update({
    required FoodLog log,
    required DateTime date,
    required int eatenMinute,
    Meal? meal,
    double? grams,
    double? cups,
    double? servings,
  }) => _change(
    () => repo.updateLog(
      id: log.id,
      date: date,
      eatenMinute: eatenMinute,
      meal: meal,
      grams: grams,
      cups: cups,
      servings: servings,
    ),
  );

  /// Logs a whole meal from the AI coach: every food, or none.
  Future<void> addAll({
    required List<FoodAmount> foods,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
  }) => _change(
    () => repo.addLogs(
      foods: foods,
      date: date,
      meal: meal,
      eatenMinute: eatenMinute,
    ),
  );

  Future<FoodAllergens> dishAllergensOf(int dishId) =>
      repo.dishAllergens(dishId);

  Future<FoodLog> addDish({
    required Dish dish,
    required DateTime date,
    required Meal meal,
    required int eatenMinute,
    required double servings,
  }) => _change(
    () => repo.addDishLog(
      dishId: dish.id,
      date: date,
      meal: meal,
      eatenMinute: eatenMinute,
      servings: servings,
    ),
  );

  Future<void> delete(FoodLog log) => _change(() => repo.deleteLog(log.id));

  Future<T> _change<T>(Future<T> Function() step) async {
    final result = await step();
    _version++;
    await refresh();
    return result;
  }

  @override
  void dispose() {
    auth.removeListener(_authChanged);
    super.dispose();
  }
}
