import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../profile/data/profile_providers.dart';
import '../../profile/domain/profile_controller.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../data/nutrition_providers.dart';
import '../../auth/domain/auth_repository.dart';
import '../domain/nutrition_controller.dart';
import '../domain/nutrition_models.dart';
import '../domain/nutrition_rules.dart';
import 'widgets/meal_widgets.dart';

/// Meals tab (SPEC section 5; mockup 10 without meal types): today's
/// calories and macros out of today's target, the chart card
/// today's food log with "+" and View Log, Recommended Meals (step 2.7l)
/// and the chart card (Week | Month).
class MealsScreen extends ConsumerStatefulWidget {
  const MealsScreen({super.key});

  @override
  ConsumerState<MealsScreen> createState() => _MealsScreenState();
}

class _MealsScreenState extends ConsumerState<MealsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    final nutrition = ref.read(nutritionControllerProvider);
    final profile = ref.read(profileControllerProvider);
    await Future.wait([
      nutrition.refresh(),
      if (profile.target == null) profile.refresh(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final nutrition = ref.watch(nutritionControllerProvider);
    final profile = ref.watch(profileControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () =>
              Future.wait([nutrition.refresh(), profile.refresh()]),
          child: ListView(
            key: const Key('meals-screen'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              const Row(
                children: [
                  Icon(Icons.restaurant, size: 24),
                  SizedBox(width: 10),
                  Text(
                    'Meals',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              CaloriesConsumedCard(nutrition: nutrition, profile: profile),
              const SizedBox(height: 14),
              // Order (Allen, 2026-12-20): Calories Consumed, Food Log, chart.
              _FoodLogCard(controller: nutrition),
              const SizedBox(height: 14),
              // Below the Food Log (Allen, 2026-12-20).
              // Loads again when the allergies change in Profile.
              _RecommendedCard(
                key: ValueKey(
                  ((profile.profile?.allergens.toList() ?? <String>[])..sort())
                      .join(','),
                ),
                nutrition: nutrition,
                profile: profile,
              ),
              const SizedBox(height: 14),
              CaloriesChartCard(controller: nutrition),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mockup "Calories Consumed": eaten today out of today's target, with a
/// white bar, and protein / carbs / fat eaten out of their targets.
class CaloriesConsumedCard extends StatelessWidget {
  const CaloriesConsumedCard({
    super.key,
    required this.nutrition,
    required this.profile,
  });

  final NutritionController nutrition;
  final ProfileController profile;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([nutrition, profile]),
      builder: (context, _) {
        final eaten = nutrition.todayTotal;
        final t = profile.target;
        final kcalTarget = t?.calories.roundToDouble();
        return InfoCard(
          key: const Key('consumed-card'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Calories Consumed',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    kcalTarget == null
                        ? '${whole(eaten.kcal)} kcal'
                        : '${whole(eaten.kcal)} / ${whole(kcalTarget)} kcal',
                    key: const Key('consumed-kcal'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: kcalTarget == null || kcalTarget <= 0
                      ? 0
                      : (eaten.kcal.roundToDouble() / kcalTarget).clamp(0, 1),
                  minHeight: 8,
                  backgroundColor: AppColors.track,
                  color: AppColors.text,
                ),
              ),
              if (t == null) ...[
                const SizedBox(height: 6),
                Text(
                  profile.loading
                      ? 'Working out your daily target…'
                      : 'Your daily target could not be worked out yet.',
                  style: const TextStyle(
                    color: AppColors.textFaint,
                    fontSize: 11.5,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  _MacroText(
                    'Protein',
                    eaten.proteinG,
                    t?.proteinG,
                    AppColors.protein,
                  ),
                  const SizedBox(width: 12),
                  _MacroText('Carbs', eaten.carbsG, t?.carbsG, AppColors.carbs),
                  const SizedBox(width: 12),
                  _MacroText('Fat', eaten.fatG, t?.fatG, AppColors.fat),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One macro: label, "eaten / target g", and a bar in its color (Allen,
/// 2026-12-20: protein red, carbs green, fat yellow). The bar stops at full
/// when the target is passed; no target = empty bar.
class _MacroText extends StatelessWidget {
  const _MacroText(this.label, this.eaten, this.target, this.color);
  final String label;
  final double eaten;
  final double? target;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 2),
        Text(
          target == null
              ? '${whole(eaten)} g'
              : '${whole(eaten)} / ${whole(target!)} g',
          key: Key('consumed-$label'),
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            key: Key('consumed-$label-bar'),
            value: target == null || target! <= 0
                ? 0
                : (eaten.roundToDouble() / target!.roundToDouble()).clamp(0, 1),
            minHeight: 6,
            backgroundColor: AppColors.track,
            color: color,
          ),
        ),
      ],
    ),
  );
}

/// Recommended Meals card (step 2.7l): the Browse Recommendations button
/// sits inside the card (Allen, 2026-12-20).
class _RecommendedCard extends StatefulWidget {
  const _RecommendedCard({
    super.key,
    required this.nutrition,
    required this.profile,
  });
  final NutritionController nutrition;
  final ProfileController profile;

  @override
  State<_RecommendedCard> createState() => _RecommendedCardState();
}

class _RecommendedCardState extends State<_RecommendedCard> {
  /// Only 3 meals that fit, from today's mix (Allen, 2026-12-20); all are on
  /// the Recommended Meals page.
  static const _shown = 3;
  List<Dish>? _dishes;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.nutrition.recommended();
      if (mounted) setState(() => _dishes = d);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _log(Dish dish) => context.push<bool>(
    AppRoutes.foodLog,
    extra: NewDishLog(dish, Meal.forMinute(widget.nutrition.nowMinute)),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.nutrition, widget.profile]),
      builder: (context, _) {
        final dishes = _dishes;
        final fit = dishes == null
            ? null
            : NutritionRules.fittingDishes(
                dishes,
                NutritionRules.kcalLeft(
                  widget.profile.target?.calories,
                  widget.nutrition.todayTotal.kcal,
                ),
              );
        return InfoCard(
          key: const Key('recommended-card'),
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Recommended Meals',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              const Text(
                'Meals without your allergies that fit your calories left '
                'today.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
              const SizedBox(height: 8),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: AppColors.error))
              else if (fit == null)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (fit.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    dishes!.isEmpty
                        ? 'No meals to recommend with your allergies and '
                              'foods to avoid.'
                        : 'No meal fits the calories you have left today.',
                    key: const Key('recommended-empty'),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 13,
                    ),
                  ),
                )
              else ...[
                // Rule 3: the top 5 for your biggest gap, then today's mix
                // (same 3 all day, new 3 each day; Allen, 2026-12-20).
                for (final d in NutritionRules.cardMeals(
                  fit,
                  target: widget.profile.target,
                  eaten: widget.nutrition.todayTotal,
                  today: widget.nutrition.today,
                  userId: widget.nutrition.auth.currentUserId ?? '',
                ).take(_shown))
                  _DishRow(dish: d, onAdd: () => _log(d)),
                if (fit.length > _shown)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 2),
                    child: Text(
                      '${fit.length - _shown} more '
                      '${fit.length - _shown == 1 ? 'meal' : 'meals'}. '
                      'Tap Browse Recommendations to see all.',
                      key: const Key('recommended-more'),
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              Material(
                color: AppColors.buttonFill,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('browse-recommendations'),
                  onTap: () => context.push(AppRoutes.dishes),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      'Browse Recommendations',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One meal in the card: Filipino name, kcal for one serving, and "+".
class _DishRow extends StatelessWidget {
  const _DishRow({required this.dish, required this.onAdd});
  final Dish dish;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: Key('recommended-dish-${dish.id}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dish.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${whole(dish.perServing.kcal)} kcal · 1 serving',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          AddRoundButton(
            key: Key('card-log-dish-${dish.id}'),
            label: 'Log ${dish.displayName}',
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}

/// Today's food log with "+"; only the 3 newest foods (the rest are in View Log).
class _FoodLogCard extends StatelessWidget {
  const _FoodLogCard({required this.controller});
  final NutritionController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final logs = controller.todayLogs;
        const shown = 3;
        return InfoCard(
          key: const Key('food-log-card'),
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Food Log',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Today',
                          style: TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AddRoundButton(
                    key: const Key('add-food'),
                    onPressed: () => context.push(AppRoutes.foodSearch),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (controller.error != null && !controller.loaded)
                Text(
                  controller.error!,
                  style: const TextStyle(color: AppColors.error),
                )
              else if (!controller.loaded)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (logs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'No food logged today. Tap + to add what you ate.',
                    key: Key('food-log-empty'),
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                )
              else ...[
                // Only the 3 newest foods (Allen, 2026-12-19); the rest are
                // in View Log.
                for (final l in logs.reversed.take(shown))
                  FoodLogRow(
                    log: l,
                    onTap: () => context.push(AppRoutes.foodLog, extra: l),
                  ),
                if (logs.length > shown)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, left: 2),
                    child: Text(
                      '${logs.length - shown} more '
                      '${logs.length - shown == 1 ? 'food' : 'foods'} today. '
                      'Tap View Log to see all.',
                      key: const Key('food-log-more'),
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
              ],
              // Inside the card, at the bottom (Allen, 2026-12-20). Same
              // dark fill as the + button so it shows on the card.
              const SizedBox(height: 12),
              Material(
                color: AppColors.buttonFill,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('open-view-log'),
                  onTap: () => context.push(AppRoutes.foodViewLog),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      'View Log',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
