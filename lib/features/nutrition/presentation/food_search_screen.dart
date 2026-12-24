import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../auth/domain/auth_repository.dart';
import '../../profile/data/profile_providers.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../data/nutrition_providers.dart';
import '../domain/nutrition_models.dart';
import '../domain/nutrition_rules.dart';
import 'widgets/meal_widgets.dart';

/// "Log Food": search the FNRI table by English or Filipino name (2+
/// letters, up to 30 results, best matches first), and the admin's dishes,
/// which come first and are marked "Meal". With an empty box it
/// shows the last 10 foods the user logged. Tap a food to enter the amount.
class FoodSearchScreen extends ConsumerStatefulWidget {
  const FoodSearchScreen({super.key});

  @override
  ConsumerState<FoodSearchScreen> createState() => _FoodSearchScreenState();
}

class _FoodSearchScreenState extends ConsumerState<FoodSearchScreen> {
  final _query = TextEditingController();
  Timer? _wait;
  int _searchNo = 0;
  bool _busy = false;
  String? _error;
  List<Food>? _results; // null = no search yet
  List<Dish> _dishes = const [];
  List<Food>? _recent;

  /// The meal for the new log: picked for you by the clock, tap to change.
  late Meal _meal = Meal.forMinute(
    ref.read(nutritionControllerProvider).nowMinute,
  );

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    try {
      final r = await ref.read(nutritionControllerProvider).recent();
      if (mounted) setState(() => _recent = r);
    } on AuthFailure {
      if (mounted) setState(() => _recent = const []);
    }
  }

  void _changed(String text) {
    _wait?.cancel();
    final q = text.trim();
    if (q.length < NutritionRules.searchMinLetters) {
      _searchNo++;
      setState(() {
        _results = null;
        _dishes = const [];
        _busy = false;
        _error = null;
      });
      return;
    }
    // Wait until typing pauses.
    _wait = Timer(const Duration(milliseconds: 300), () => _search(q));
  }

  Future<void> _search(String q) async {
    final no = ++_searchNo;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final found = await ref.read(nutritionControllerProvider).search(q);
      if (!mounted || no != _searchNo) return;
      setState(() {
        _results = found.foods;
        _dishes = found.dishes;
        _busy = false;
      });
    } on AuthFailure catch (e) {
      if (!mounted || no != _searchNo) return;
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  Future<void> _pick(Food food) => _log(NewFoodLog(food, _meal));

  Future<void> _pickDish(Dish dish) => _log(NewDishLog(dish, _meal));

  /// [log] is a NewFoodLog or a NewDishLog.
  Future<void> _log(Object log) async {
    final saved = await context.push<bool>(AppRoutes.foodLog, extra: log);
    if (saved == true && mounted) context.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final typed = _query.text.trim().length >= NutritionRules.searchMinLetters;
    final list = typed ? _results : _recent;
    return GlowScaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [BackPill(onPressed: () => context.pop())]),
              const SizedBox(height: 16),
              const Text(
                'Log Food',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'From the FNRI Philippine Food Composition Table.',
                style: TextStyle(color: AppColors.glowTextMuted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              MealPills(
                selected: _meal,
                onPick: (m) => setState(() => _meal = m),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('food-search'),
                controller: _query,
                autofocus: true,
                maxLength: NutritionRules.searchMaxLetters,
                textInputAction: TextInputAction.search,
                onChanged: _changed,
                onSubmitted: (t) {
                  if (t.trim().length >= NutritionRules.searchMinLetters) {
                    _wait?.cancel();
                    _search(t.trim());
                  }
                },
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Search a food or meal (English or Filipino)',
                  counterText: '',
                  isDense: true,
                  prefixIcon: const Icon(
                    Icons.search,
                    color: AppColors.glowTextMuted,
                    size: 20,
                  ),
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _query.clear();
                            _changed('');
                          },
                        ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(child: _body(typed, list)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(bool typed, List<Food>? list) {
    if (typed && _error != null) {
      return Text(
        _error!,
        key: const Key('search-error'),
        style: const TextStyle(color: AppColors.error),
      );
    }
    if ((typed && (_busy || list == null)) || (!typed && list == null)) {
      return const Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.all(20),
          child: CircularProgressIndicator(),
        ),
      );
    }
    final foods = list!;
    final dishes = typed ? _dishes : const <Dish>[];
    String count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
    final header = typed
        ? (foods.isEmpty && dishes.isEmpty
              ? 'No foods found. Try another word or the Filipino name.'
              : foods.length >= 30
              ? 'Showing the first 30 matches. Type more to narrow it down.'
              : '${[
                  if (dishes.isNotEmpty) count(dishes.length, 'meal'), //
                  if (foods.isNotEmpty) count(foods.length, 'food'),
                ].join(' and ')} found')
        : (foods.isEmpty
              ? 'Type at least 2 letters to search. Foods you log will show '
                    'here next time.'
              : 'Recent foods');
    final mine =
        ref.read(profileControllerProvider).profile?.allergens ?? const {};
    return ListView(
      key: const Key('search-results'),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8, left: 2),
          child: Text(
            header,
            key: const Key('search-header'),
            style: const TextStyle(
              color: AppColors.glowTextMuted,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        for (final d in dishes)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: DishResultTile(
              dish: d,
              userAllergens: mine,
              onTap: () => _pickDish(d),
            ),
          ),
        for (final f in foods)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FoodResultTile(
              food: f,
              userAllergens: mine,
              onTap: () => _pick(f),
            ),
          ),
      ],
    );
  }
}

/// One search result: Filipino name, English name, and the calories of the
/// usual portion ("206 kcal / 1 cup (160 g)"), else of 100 g.
class FoodResultTile extends StatelessWidget {
  const FoodResultTile({
    super.key,
    required this.food,
    required this.onTap,
    this.userAllergens = const {},
  });
  final Food food;
  final VoidCallback onTap;

  /// The user's own allergy codes: those pills turn red.
  final Set<String> userAllergens;

  @override
  Widget build(BuildContext context) {
    final usual = food.portions.firstOrNull;
    return InfoCard(
      key: Key('food-${food.id}'),
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  food.displayName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (food.smallName != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    food.smallName!,
                    style: const TextStyle(
                      color: AppColors.glowTextMuted,
                      fontSize: 12.5,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  usual == null
                      ? '${whole(food.kcal)} kcal / 100 g'
                      : '${whole(food.kcal * usual.grams / 100)} kcal / '
                            '${usual.name} '
                            '(${NutritionRules.gramsText(usual.grams)})',
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (!food.allergens.isEmpty) ...[
                  const SizedBox(height: 6),
                  AllergenPills(
                    allergens: food.allergens,
                    userAllergens: userAllergens,
                  ),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.glowTextFaint),
        ],
      ),
    );
  }
}

/// One of the admin's dishes in the search: its name, "Meal", and the
/// calories of one serving.
class DishResultTile extends StatelessWidget {
  const DishResultTile({
    super.key,
    required this.dish,
    required this.onTap,
    this.userAllergens = const {},
  });
  final Dish dish;
  final VoidCallback onTap;

  /// The user's own allergy codes: those pills turn red.
  final Set<String> userAllergens;

  @override
  Widget build(BuildContext context) => InfoCard(
    key: Key('dish-result-${dish.id}'),
    onTap: onTap,
    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dish.displayName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (dish.altName != null) ...[
                const SizedBox(height: 2),
                Text(
                  dish.name,
                  style: const TextStyle(
                    color: AppColors.glowTextMuted,
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                'Meal · ${whole(dish.perServing.kcal)} kcal / serving '
                '(${NutritionRules.gramsText(dish.servingGrams)})',
                style: const TextStyle(
                  color: AppColors.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!dish.allergens.isEmpty) ...[
                const SizedBox(height: 6),
                AllergenPills(
                  allergens: dish.allergens,
                  userAllergens: userAllergens,
                ),
              ],
            ],
          ),
        ),
        const Icon(Icons.chevron_right, color: AppColors.glowTextFaint),
      ],
    ),
  );
}
