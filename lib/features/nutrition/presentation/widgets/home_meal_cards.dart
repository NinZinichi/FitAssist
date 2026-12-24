import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/card_outline.dart';
import '../../../../core/widgets/glow_background.dart';
import '../../../profile/domain/profile_controller.dart';
import '../../../profile/presentation/widgets/profile_widgets.dart';
import '../../domain/nutrition_controller.dart';
import 'meal_widgets.dart';

/// Home, placed like mockup 08: on the left the "Calories Consumed Today"
/// ring (eaten from the food log out of today's target), on the right
/// four pills where the mockup has meal types (FitAssist has none):
/// Protein, Carbs and Fat eaten out of their targets, and "+ Log food".
/// The ring and the macro pills open the Meals tab.
class HomeMealsRow extends StatelessWidget {
  const HomeMealsRow({
    super.key,
    required this.nutrition,
    required this.profile,
  });

  final NutritionController nutrition;
  final ProfileController profile;

  @override
  Widget build(BuildContext context) {
    final t = profile.target;
    final eaten = nutrition.todayTotal;
    void openMeals() => context.go(AppRoutes.meals);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: InfoCard(
              key: const Key('calories-card'),
              onTap: openMeals,
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Calories Consumed\nToday',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (t == null && profile.loading)
                    const SizedBox(
                      height: 120,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else
                    CaloriesRing(
                      eaten: eaten.kcal,
                      target: t?.calories,
                      size: 120,
                      stroke: 9,
                      valueKey: const Key('calories-eaten'),
                      targetKey: const Key('calories-target'),
                    ),
                  if (t == null && !profile.loading) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Daily target not worked out yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: GlowBackground.faintOf(context),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _Pill(
                  label: 'Protein',
                  value: _of(eaten.proteinG, t?.proteinG),
                  onTap: openMeals,
                ),
                _Pill(
                  label: 'Carbs',
                  value: _of(eaten.carbsG, t?.carbsG),
                  onTap: openMeals,
                ),
                _Pill(
                  label: 'Fat',
                  value: _of(eaten.fatG, t?.fatG),
                  onTap: openMeals,
                ),
                _Pill(
                  key: const Key('home-log-food'),
                  label: 'Log food',
                  icon: Icons.add,
                  onTap: () => context.push(AppRoutes.foodSearch),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _of(double eaten, double? target) => target == null
      ? '${whole(eaten)} g'
      : '${whole(eaten)} / ${whole(target)} g';
}

class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.label,
    this.value,
    this.icon,
    required this.onTap,
  });

  final String label;
  final String? value;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const shape = StadiumBorder();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: CardOutline(
        radius: 100,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            gradient: GlowBackground.cardGradientOf(context),
            shape: shape,
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 18, color: AppColors.text),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (value != null)
                      Text(
                        value!,
                        key: Key('macro-$label'),
                        style: TextStyle(
                          color: GlowBackground.mutedOf(context),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mockup "Weekly Calories": this week (Sunday to Saturday) from the food
/// log, today's bar in white, "Avg N kcal" over the days with food.
class WeeklyCaloriesCard extends StatelessWidget {
  const WeeklyCaloriesCard({super.key, required this.nutrition});
  final NutritionController nutrition;

  @override
  Widget build(BuildContext context) {
    final week = nutrition.week;
    return InfoCard(
      key: const Key('weekly-calories'),
      onTap: () => context.go(AppRoutes.meals),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Weekly Calories',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                'Avg ${whole(week.averageKcal)} kcal',
                key: const Key('weekly-average'),
                style: TextStyle(
                  color: GlowBackground.mutedOf(context),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Text(
            'This week (Sunday to Saturday)',
            style: TextStyle(
              color: GlowBackground.faintOf(context),
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 12),
          CaloriesBars(days: week.days, today: nutrition.today, height: 140),
        ],
      ),
    );
  }
}
