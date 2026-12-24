import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/card_outline.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../auth/domain/auth_repository.dart';
import '../../nutrition/data/nutrition_providers.dart';
import '../../nutrition/data/supabase_nutrition_repository.dart';
import '../../nutrition/domain/nutrition_controller.dart';
import '../../nutrition/domain/nutrition_models.dart';
import '../../nutrition/domain/nutrition_rules.dart';
import '../../nutrition/presentation/food_log_screen.dart' show PickRow;
import '../../nutrition/presentation/widgets/meal_widgets.dart';
import '../../profile/data/profile_providers.dart';
import '../domain/coach_controller.dart';
import '../domain/coach_meal.dart';

/// "1 cup (160 g)", "1.5 × piece (90 g)".
String _amount(CoachMealItem i) {
  final grams = NutritionRules.gramsText(i.grams);
  return i.count == 1
      ? '${i.portionName} ($grams)'
      : '${NutritionRules.numberText(i.count)} × '
            '${NutritionRules.unitName(i.portionName)} ($grams)';
}

String _macros(CoachMeal m) =>
    'Protein ${whole(m.proteinG)} g · Carbs ${whole(m.carbsG)} g · '
    'Fat ${whole(m.fatG)} g';

/// A meal the coach suggests, under its answer: the foods, the total, what
/// today looks like after it, and Log This Meal (SPEC section 8).
class CoachMealCard extends ConsumerWidget {
  const CoachMealCard({super.key, required this.meal, required this.coach});

  final CoachMeal meal;
  final CoachController coach;

  Future<void> _log(BuildContext context) async {
    final logged = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => LogMealSheet(meal: meal),
    );
    if (logged == true) coach.markLogged(meal);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nutrition = ref.watch(nutritionControllerProvider);
    final profile = ref.watch(profileControllerProvider);
    final logged = coach.isLogged(meal);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: CardOutline(
        radius: 18,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.glassCard, // the coach's bubble
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                meal.name,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              for (final i in meal.items) _ItemRow(item: i),
              const SizedBox(height: 6),
              Text(
                '${whole(meal.kcal)} kcal',
                key: const Key('coach-meal-kcal'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                _macros(meal),
                style: const TextStyle(
                  color: AppColors.glowTextMuted,
                  fontSize: 12.5,
                ),
              ),
              if (!logged)
                ListenableBuilder(
                  listenable: Listenable.merge([nutrition, profile]),
                  builder: (_, _) {
                    final t = profile.target;
                    if (t == null || !nutrition.loaded) {
                      return const SizedBox.shrink();
                    }
                    final e = nutrition.todayTotal;
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'After this meal: ${whole(e.kcal + meal.kcal)} / '
                        '${whole(t.calories)} kcal · '
                        'Protein ${whole(e.proteinG + meal.proteinG)} / '
                        '${whole(t.proteinG)} g · '
                        'Carbs ${whole(e.carbsG + meal.carbsG)} / '
                        '${whole(t.carbsG)} g · '
                        'Fat ${whole(e.fatG + meal.fatG)} / ${whole(t.fatG)} g',
                        key: const Key('coach-meal-after'),
                        style: const TextStyle(
                          color: AppColors.glowTextMuted,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    );
                  },
                ),
              const SizedBox(height: 12),
              if (logged)
                const Text(
                  'Logged ✓',
                  key: Key('coach-meal-logged'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w800),
                )
              else
                Material(
                  color: AppColors.buttonFill,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const Key('coach-log-meal'),
                    onTap: () => _log(context),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Log This Meal',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, this.below});
  final CoachMealItem item;
  final Widget? below;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.displayName, style: const TextStyle(fontSize: 14)),
              Text(
                _amount(item),
                style: const TextStyle(
                  color: AppColors.glowTextMuted,
                  fontSize: 12.5,
                ),
              ),
              ?below,
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${whole(item.kcal)} kcal',
          style: const TextStyle(color: AppColors.glowTextMuted, fontSize: 13),
        ),
      ],
    ),
  );
}

/// Asked before a coach's meal is logged: which meal and what time today. All
/// its foods are saved together, or none.
class LogMealSheet extends ConsumerStatefulWidget {
  const LogMealSheet({super.key, required this.meal});
  final CoachMeal meal;

  @override
  ConsumerState<LogMealSheet> createState() => _LogMealSheetState();
}

class _LogMealSheetState extends ConsumerState<LogMealSheet> {
  late final NutritionController _nutrition = ref.read(
    nutritionControllerProvider,
  );
  late int _minute = _nutrition.nowMinute;
  late Meal _meal = Meal.forMinute(_minute);
  final _allergens = <int, FoodAllergens>{};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final i in widget.meal.items) {
      _loadAllergens(i.foodId);
    }
  }

  Future<void> _loadAllergens(int foodId) async {
    try {
      final a = await _nutrition.allergensOf(foodId);
      if (mounted) setState(() => _allergens[foodId] = a);
    } on AuthFailure {
      // Only the pills are missing; the server already left out allergies.
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _minute ~/ 60, minute: _minute % 60),
      helpText: 'What time did you eat it?',
    );
    if (picked == null || !mounted) return;
    final minute = picked.hour * 60 + picked.minute;
    setState(() {
      if (NutritionRules.timeIsLater(
        _nutrition.today,
        minute,
        _nutrition.now(),
      )) {
        _error = MealMessages.laterTime;
      } else {
        _minute = minute;
        _error = null;
      }
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _nutrition.addAll(
        foods: [
          for (final i in widget.meal.items)
            FoodAmount(
              foodId: i.foodId,
              grams: i.cups == null ? i.grams : null,
              cups: i.cups,
            ),
        ],
        date: _nutrition.today,
        meal: _meal,
        eatenMinute: _minute,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on AuthFailure catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine =
        ref.watch(profileControllerProvider).profile?.allergens ?? const {};
    return SafeArea(
      child: SingleChildScrollView(
        key: const Key('log-meal-sheet'),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.meal.name,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            for (final i in widget.meal.items)
              _ItemRow(
                item: i,
                below: AllergenPills(
                  allergens: _allergens[i.foodId] ?? FoodAllergens.none,
                  userAllergens: mine,
                ),
              ),
            Text(
              '${whole(widget.meal.kcal)} kcal · ${_macros(widget.meal)}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 16),
            MealPills(
              selected: _meal,
              onPick: (m) => setState(() => _meal = m),
            ),
            const SizedBox(height: 10),
            PickRow(
              rowKey: const Key('log-meal-time'),
              valueKey: const Key('log-meal-time-text'),
              icon: Icons.schedule,
              label: 'Time today',
              value: NutritionRules.timeText(_minute),
              onTap: _pickTime,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                key: const Key('log-meal-error'),
                style: const TextStyle(color: AppColors.error),
              ),
            ],
            const SizedBox(height: 16),
            GradientButton(
              key: const Key('log-meal-save'),
              label: _busy ? 'Saving…' : 'Add to Food Log',
              onPressed: _busy ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
