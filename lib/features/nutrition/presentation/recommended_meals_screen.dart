import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/gradient_text.dart';
import '../../auth/domain/auth_repository.dart';
import '../../profile/data/profile_providers.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../data/nutrition_providers.dart';
import '../domain/nutrition_controller.dart';
import '../domain/nutrition_models.dart';
import '../domain/nutrition_rules.dart';
import 'widgets/meal_widgets.dart';

/// Recommended Meals (SPEC section 5, step 2.7l): dishes with none of the
/// user's allergies or foods to avoid (the database leaves those out) whose
/// one serving fits today's calories left. Each has kcal and macros per
/// serving, its allergen pills and "+", which opens Log Meal to confirm.
class RecommendedMealsScreen extends ConsumerStatefulWidget {
  const RecommendedMealsScreen({super.key});

  @override
  ConsumerState<RecommendedMealsScreen> createState() =>
      _RecommendedMealsScreenState();
}

class _RecommendedMealsScreenState
    extends ConsumerState<RecommendedMealsScreen> {
  late final NutritionController _controller;
  List<Dish>? _dishes;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(nutritionControllerProvider);
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await _controller.recommended();
      if (mounted) setState(() => _dishes = d);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _log(Dish dish) async {
    final saved = await context.push<bool>(
      AppRoutes.foodLog,
      extra: NewDishLog(dish, Meal.forMinute(_controller.nowMinute)),
    );
    if (saved == true && mounted) context.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final target = profile.target?.calories.roundToDouble();
            // Calories left today: target − eaten (never below 0).
            final left = target == null
                ? null
                : (target - _controller.todayTotal.kcal.roundToDouble())
                      .clamp(0, double.infinity)
                      .toDouble();
            final dishes = _dishes;
            final fit = dishes == null
                ? null
                : [
                    for (final d in dishes)
                      if (NutritionRules.fitsCaloriesLeft(d, left)) d,
                  ];
            return RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                key: const Key('recommended-meals'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                children: [
                  Row(children: [BackPill(onPressed: () => context.pop())]),
                  const SizedBox(height: 16),
                  const GradientText(
                    'Recommended Meals',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    left == null
                        ? 'Meals without your allergies. Your daily target '
                              'is not worked out yet, so calories are not '
                              'checked.'
                        : 'Meals without your allergies that fit the '
                              '${whole(left)} kcal you have left today.',
                    key: const Key('dishes-intro'),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_error != null)
                    Text(
                      _error!,
                      style: const TextStyle(color: AppColors.error),
                    )
                  else if (fit == null)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (fit.isEmpty)
                    InfoCard(
                      key: const Key('dishes-empty'),
                      child: Text(
                        dishes!.isEmpty
                            ? 'No meals to recommend with your allergies and '
                                  'foods to avoid.'
                            : 'No meal fits the calories you have left '
                                  'today.',
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  else
                    for (final d in fit) ...[
                      _DishCard(
                        dish: d,
                        userAllergens: profile.profile?.allergens ?? const {},
                        onAdd: () => _log(d),
                      ),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DishCard extends StatelessWidget {
  const _DishCard({
    required this.dish,
    required this.userAllergens,
    required this.onAdd,
  });

  final Dish dish;
  final Set<String> userAllergens;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final s = dish.perServing;
    return InfoCard(
      key: Key('dish-${dish.id}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dish.displayName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (dish.altName != null)
                  Text(
                    dish.name,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  '${whole(s.kcal)} kcal · 1 serving '
                  '(${NutritionRules.gramsText(dish.servingGrams)})',
                  key: Key('dish-${dish.id}-kcal'),
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                Text(
                  'Protein ${whole(s.proteinG)} g · Carbs '
                  '${whole(s.carbsG)} g · Fat ${whole(s.fatG)} g',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
                if (!dish.allergens.isEmpty) ...[
                  const SizedBox(height: 8),
                  AllergenPills(
                    allergens: dish.allergens,
                    userAllergens: userAllergens,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          AddRoundButton(
            key: Key('log-dish-${dish.id}'),
            label: 'Log ${dish.displayName}',
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}
