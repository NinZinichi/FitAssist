import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../data/nutrition_providers.dart';
import '../domain/nutrition_controller.dart';
import '../domain/nutrition_models.dart';
import '../domain/nutrition_rules.dart';
import 'widgets/meal_widgets.dart';

/// View Log (SPEC section 5), with its own Day | Week | Month switch.
/// Day: every food with its amount and kcal, and the day's total; tap a
/// food to edit or delete it. Week / Month: each day's kcal and protein /
/// carbs / fat; tap a day to open it in Day. Never past today.
class ViewLogScreen extends ConsumerStatefulWidget {
  const ViewLogScreen({super.key});

  @override
  ConsumerState<ViewLogScreen> createState() => _ViewLogScreenState();
}

class _ViewLogScreenState extends ConsumerState<ViewLogScreen>
    with PeriodLoader {
  late final NutritionController _controller;

  /// Meal filter (Allen, 2026-12-19): null = All. Starts at All each time
  /// View Log opens.
  Meal? _meal;

  @override
  NutritionController get nutrition => _controller;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(nutritionControllerProvider);
    period = Period.day;
    anchor = _controller.today;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) loadPeriod();
    });
  }

  void _openDay(DateTime day) {
    period = Period.day;
    anchor = day;
    loadPeriod();
  }

  @override
  Widget build(BuildContext context) {
    return GlowScaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            if (data != null) reloadIfChanged();
            final today = _controller.today;
            return ListView(
              key: const Key('view-log'),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                Row(children: [BackPill(onPressed: () => context.pop())]),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Food Log',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    MealFilterPill(
                      value: _meal,
                      onChanged: (m) => setState(() => _meal = m),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PeriodToggle(
                  value: period,
                  onChanged: setPeriod,
                  keyPrefix: 'log',
                ),
                const SizedBox(height: 6),
                PeriodArrows(
                  label: periodLabel(period, anchor, today),
                  onBack: canGoBack ? () => movePeriod(-1) : null,
                  onNext: canGoNext ? () => movePeriod(1) : null,
                  keyPrefix: 'log',
                ),
                const SizedBox(height: 6),
                FutureBuilder<PeriodData>(
                  future: data,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return InfoCard(
                        child: Column(
                          children: [
                            Text(
                              snap.error.toString(),
                              style: const TextStyle(color: AppColors.error),
                            ),
                            TextButton(
                              onPressed: loadPeriod,
                              child: const Text('Try Again'),
                            ),
                          ],
                        ),
                      );
                    }
                    final all = snap.data;
                    if (all == null || all.period != period) {
                      return const Padding(
                        padding: EdgeInsets.all(30),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final d = NutritionRules.forMeal(all, _meal);
                    return d.period == Period.day
                        ? _DayList(data: d, meal: _meal)
                        : _DaysList(
                            data: d,
                            today: today,
                            firstDay: nutrition.firstDay,
                            meal: _meal,
                            onOpen: _openDay,
                          );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// "food", or "lunch" when the meal filter is on.
String _what(Meal? meal) => meal?.label.toLowerCase() ?? 'food';

class _DayList extends StatelessWidget {
  const _DayList({required this.data, this.meal});
  final PeriodData data;
  final Meal? meal;

  @override
  Widget build(BuildContext context) {
    final day = data.days.first;
    // Nothing logged: only a gray line, no card (Allen, 2026-12-20).
    if (data.logs.isEmpty) {
      return Padding(
        key: const Key('log-view-day'),
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Text(
          'No ${_what(meal)} logged in this day.',
          key: const Key('log-day-empty'),
          style: const TextStyle(
            color: AppColors.glowTextMuted,
            fontSize: 12.5,
          ),
        ),
      );
    }
    return InfoCard(
      key: const Key('log-view-day'),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...[
            // Latest first (Allen, 2026-12-19), like the Meals card.
            for (final l in data.logs.reversed)
              FoodLogRow(
                log: l,
                onTap: () => context.push(AppRoutes.foodLog, extra: l),
              ),
            const Divider(color: AppColors.divider, height: 20),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Total',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  '${whole(day.kcal)} kcal',
                  key: const Key('log-day-total'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 18),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _macros(day),
              style: const TextStyle(
                color: AppColors.glowTextMuted,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _macros(DayTotal d) =>
    'Protein ${whole(d.proteinG)} g · Carbs ${whole(d.carbsG)} g · '
    'Fat ${whole(d.fatG)} g';

class _DaysList extends StatelessWidget {
  const _DaysList({
    required this.data,
    required this.today,
    required this.firstDay,
    required this.onOpen,
    this.meal,
  });

  final PeriodData data;
  final DateTime today;
  final DateTime? firstDay;
  final ValueChanged<DateTime> onOpen;
  final Meal? meal;

  @override
  Widget build(BuildContext context) {
    final week = data.period == Period.week;
    // A week lists its days from sign-up up to today; a month only days
    // with food.
    final first = firstDay;
    final days = [
      for (final d in data.days)
        if (!d.date.isAfter(today) &&
            (first == null || !d.date.isBefore(first)) &&
            (week || d.hasLogs) &&
            // An empty week shows only the gray line, no day cards
            // (Allen, 2026-12-20).
            data.loggedDays > 0)
          d,
    ].reversed.toList();
    final total = data.days.fold<double>(0, (s, d) => s + d.kcal);
    return Column(
      key: Key('log-view-${data.period.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            data.loggedDays == 0
                ? (week
                      ? 'No ${_what(meal)} logged this week.'
                      : 'No ${_what(meal)} logged.')
                : 'Total ${whole(total)} kcal · Avg ${whole(data.averageKcal)} '
                      'kcal over ${data.loggedDays} logged '
                      '${data.loggedDays == 1 ? 'day' : 'days'}',
            key: const Key('log-period-summary'),
            style: const TextStyle(
              color: AppColors.glowTextMuted,
              fontSize: 12.5,
            ),
          ),
        ),
        for (final d in days)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InfoCard(
              key: Key('log-date-${d.date.day}'),
              onTap: () => onOpen(d.date),
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat('EEE, MMM d').format(d.date),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          d.hasLogs ? _macros(d) : 'No ${_what(meal)} logged',
                          style: const TextStyle(
                            color: AppColors.glowTextMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${whole(d.kcal)} kcal',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    color: AppColors.glowTextFaint,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
