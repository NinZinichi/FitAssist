import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../onboarding/domain/onboarding_options.dart';
import '../../../onboarding/presentation/widgets/choice_widgets.dart';
import '../../../profile/domain/user_profile.dart';
import '../../../profile/presentation/widgets/profile_widgets.dart';
import '../../domain/nutrition_controller.dart';
import '../../domain/nutrition_models.dart';
import '../../domain/nutrition_rules.dart';

final _whole = NumberFormat('#,##0');

/// "1,234" (calories and grams are shown as whole numbers, SPEC 6b).
String whole(double v) => _whole.format(v.round());

/// Weekday letters, Sunday first (SPEC section 4: S M T W TH F S).
const weekLetters = ['S', 'M', 'T', 'W', 'TH', 'F', 'S'];

/// Big ring: eaten out of the target. Over the target the ring stays full
/// and the real number shows (no warning color; Allen, 2026-12-19).
class CaloriesRing extends StatelessWidget {
  const CaloriesRing({
    super.key,
    required this.eaten,
    required this.target,
    this.size = 150,
    this.stroke = 11,
    this.valueKey,
    this.targetKey,
  });

  final double eaten;

  /// Null when no target was saved for that day.
  final double? target;
  final double size;
  final double stroke;
  final Key? valueKey;
  final Key? targetKey;

  @override
  Widget build(BuildContext context) {
    final t = target?.roundToDouble();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: NutritionRules.fill(eaten.roundToDouble(), t),
            strokeWidth: stroke,
            strokeCap: StrokeCap.round,
            backgroundColor: AppColors.track,
            color: AppColors.text,
          ),
          Center(
            child: Padding(
              padding: EdgeInsets.all(stroke + 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      whole(eaten),
                      key: valueKey,
                      style: TextStyle(
                        fontSize: size * 0.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      t == null ? 'kcal' : '/ ${whole(t)} kcal',
                      key: targetKey,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: math.max(11, size * 0.083),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Protein  68 / 112 g" with a thin white bar.
class MacroBar extends StatelessWidget {
  const MacroBar({
    super.key,
    required this.label,
    required this.eaten,
    this.target,
    this.valueKey,
  });

  final String label;
  final double eaten;
  final double? target;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final t = target?.roundToDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                ),
              ),
            ),
            Text(
              t == null
                  ? '${whole(eaten)} g'
                  : '${whole(eaten)} / ${whole(t)} g',
              key: valueKey,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: NutritionRules.fill(eaten.roundToDouble(), t),
            minHeight: 6,
            backgroundColor: AppColors.track,
            color: AppColors.text,
          ),
        ),
      ],
    );
  }
}

/// Day | Week | Month switch.
class PeriodToggle extends StatelessWidget {
  const PeriodToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.keyPrefix = 'period',
  });

  final Period value;
  final ValueChanged<Period> onChanged;
  final String keyPrefix;

  static const _labels = {
    Period.day: 'Day',
    Period.week: 'Week',
    Period.month: 'Month',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const ShapeDecoration(
        color: AppColors.buttonFill,
        shape: StadiumBorder(),
      ),
      child: Row(
        children: [
          for (final p in Period.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: p == value,
                child: Material(
                  color: p == value ? AppColors.text : Colors.transparent,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: Key('$keyPrefix-${p.name}'),
                    onTap: () => onChanged(p),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        _labels[p]!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p == value
                              ? AppColors.background
                              : AppColors.textMuted,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "‹  Today  ›", "‹  Dec 13 – 19  ›", "‹  December 2026  ›".
String periodLabel(Period period, DateTime anchor, DateTime today) {
  final (from, to) = NutritionRules.range(period, anchor);
  switch (period) {
    case Period.day:
      if (NutritionRules.sameDay(from, today)) return 'Today';
      if (NutritionRules.sameDay(
        from,
        today.subtract(const Duration(days: 1)),
      )) {
        return 'Yesterday';
      }
      return DateFormat('EEE, MMM d').format(from);
    case Period.week:
      final sameMonth = from.month == to.month;
      final text = sameMonth
          ? '${DateFormat('MMM d').format(from)} – ${to.day}'
          : '${DateFormat('MMM d').format(from)} – ${DateFormat('MMM d').format(to)}';
      return NutritionRules.sameDay(from, NutritionRules.weekStart(today))
          ? 'This week · $text'
          : text;
    case Period.month:
      return DateFormat('MMMM y').format(from);
  }
}

class PeriodArrows extends StatelessWidget {
  const PeriodArrows({
    super.key,
    required this.label,
    required this.onBack,
    required this.onNext,
    this.keyPrefix = 'period',
  });

  final String label;
  final VoidCallback? onBack;

  /// Null on the latest period (no future).
  final VoidCallback? onNext;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          key: Key('$keyPrefix-back'),
          onPressed: onBack,
          icon: const Icon(Icons.chevron_left, semanticLabel: 'Earlier'),
        ),
        Expanded(
          child: Text(
            label,
            key: Key('$keyPrefix-label'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ),
        IconButton(
          key: Key('$keyPrefix-next'),
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right, semanticLabel: 'Later'),
        ),
      ],
    );
  }
}

/// Monochrome pill bars (mockup "Weekly Calories"): one bar per day,
/// today's in white, others gray; days after today have no bar.
class CaloriesBars extends StatelessWidget {
  const CaloriesBars({
    super.key,
    required this.days,
    required this.today,
    this.height = 150,
  });

  final List<DayTotal> days;
  final DateTime today;
  final double height;

  @override
  Widget build(BuildContext context) {
    final month = days.length > 7;
    final most = days.fold<double>(0, (m, d) => math.max(m, d.kcal));
    // Lines every 500 kcal; at least 0-2,000 like the mockup.
    final maxY = math.max(2000.0, (most / 500).ceil() * 500.0);
    final barWidth = month ? 5.0 : 17.0;
    return SizedBox(
      height: height,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          minY: 0,
          alignment: BarChartAlignment.spaceAround,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: maxY / 4,
            getDrawingHorizontalLine: (v) => FlLine(
              color: v == 0 ? AppColors.track : const Color(0xFF171717),
              strokeWidth: 1,
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => AppColors.buttonFill,
              getTooltipItem: (group, _, rod, _) {
                final d = days[group.x];
                return BarTooltipItem(
                  '${DateFormat('MMM d').format(d.date)}\n${whole(d.kcal)} kcal',
                  const TextStyle(
                    color: AppColors.text,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                );
              },
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            leftTitles: const AxisTitles(),
            rightTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                interval: maxY / 4,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(
                    whole(v),
                    style: const TextStyle(
                      color: AppColors.textFaint,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (i < 0 || i >= days.length) return const SizedBox();
                  final d = days[i];
                  final isToday = NutritionRules.sameDay(d.date, today);
                  final label = month
                      ? (d.day == 1 || d.day % 5 == 0 ? '${d.day}' : '')
                      : weekLetters[d.date.weekday % 7];
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      label,
                      style: TextStyle(
                        color: isToday ? AppColors.text : AppColors.textFaint,
                        fontSize: 11,
                        fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < days.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: days[i].date.isAfter(today) ? 0 : days[i].kcal,
                    width: barWidth,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                    color: NutritionRules.sameDay(days[i].date, today)
                        ? AppColors.text
                        : AppColors.textFaint,
                  ),
                ],
              ),
          ],
        ),
        duration: Duration.zero,
      ),
    );
  }
}

extension on DayTotal {
  int get day => date.day;
}

/// Loads one period's data from [controller] and loads again whenever the
/// food log changes (its version goes up).
mixin PeriodLoader<T extends StatefulWidget> on State<T> {
  NutritionController get nutrition;
  late Period period;
  late DateTime anchor;
  Future<PeriodData>? data;
  int _version = -1;

  void loadPeriod() {
    _version = nutrition.version;
    final f = nutrition.loadPeriod(period, anchor);
    setState(() {
      data = f;
    });
  }

  /// Call from build: loads again after an add, edit or delete.
  void reloadIfChanged() {
    if (nutrition.version != _version) {
      _version = nutrition.version;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) loadPeriod();
      });
    }
  }

  void setPeriod(Period p) {
    period = p;
    anchor = nutrition.today;
    loadPeriod();
  }

  void movePeriod(int steps) {
    anchor = NutritionRules.move(period, anchor, steps);
    loadPeriod();
  }

  /// The ‹ arrow goes back no further than the sign-up day.
  bool get canGoBack {
    final first = nutrition.firstDay;
    if (first == null) return true;
    final (from, _) = NutritionRules.range(period, anchor);
    return from.isAfter(first);
  }

  bool get canGoNext =>
      !NutritionRules.isLatest(period, anchor, nutrition.today);
}

/// The chart card on the Meals tab: Day | Week | Month.
/// Day: ring (eaten out of that day's target) and the three macros.
/// Week / Month: one bar per day, "Avg N kcal" over the days with food.
class CaloriesChartCard extends StatefulWidget {
  const CaloriesChartCard({super.key, required this.controller});
  final NutritionController controller;

  @override
  State<CaloriesChartCard> createState() => _CaloriesChartCardState();
}

class _CaloriesChartCardState extends State<CaloriesChartCard>
    with PeriodLoader {
  @override
  NutritionController get nutrition => widget.controller;

  @override
  void initState() {
    super.initState();
    period = Period.week;
    anchor = nutrition.today;
    _versionAtStart();
  }

  void _versionAtStart() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) loadPeriod();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: nutrition,
      builder: (context, _) {
        if (data != null) reloadIfChanged();
        final today = nutrition.today;
        return InfoCard(
          key: const Key('chart-card'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Calories',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              PeriodToggle(
                value: period,
                onChanged: setPeriod,
                keyPrefix: 'chart',
              ),
              const SizedBox(height: 4),
              PeriodArrows(
                label: periodLabel(period, anchor, today),
                onBack: canGoBack ? () => movePeriod(-1) : null,
                onNext: canGoNext ? () => movePeriod(1) : null,
                keyPrefix: 'chart',
              ),
              FutureBuilder<PeriodData>(
                future: data,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Text(
                            snap.error.toString(),
                            textAlign: TextAlign.center,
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
                  final d = snap.data;
                  if (d == null || d.period != period) {
                    return const SizedBox(
                      height: 190,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  return d.period == Period.day
                      ? _DayChart(data: d)
                      : _BarsChart(data: d, today: today);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DayChart extends StatelessWidget {
  const _DayChart({required this.data});
  final PeriodData data;

  @override
  Widget build(BuildContext context) {
    final day = data.days.first;
    final DailyTarget? t = data.targets[day.date];
    return Column(
      key: const Key('chart-view-day'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        Center(
          child: CaloriesRing(
            eaten: day.kcal,
            target: t?.calories,
            size: 140,
            valueKey: const Key('chart-day-kcal'),
          ),
        ),
        if (t == null) ...[
          const SizedBox(height: 8),
          const Text(
            'No daily target was saved for this day.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textFaint, fontSize: 11.5),
          ),
        ],
        const SizedBox(height: 14),
        MacroBar(label: 'Protein', eaten: day.proteinG, target: t?.proteinG),
        const SizedBox(height: 10),
        MacroBar(label: 'Carbs', eaten: day.carbsG, target: t?.carbsG),
        const SizedBox(height: 10),
        MacroBar(label: 'Fat', eaten: day.fatG, target: t?.fatG),
      ],
    );
  }
}

class _BarsChart extends StatelessWidget {
  const _BarsChart({required this.data, required this.today});
  final PeriodData data;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final n = data.loggedDays;
    return Column(
      key: Key('chart-view-${data.period.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Avg ${whole(data.averageKcal)} kcal',
              key: const Key('chart-average'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                n == 0
                    ? 'no food logged'
                    : 'over $n logged ${n == 1 ? 'day' : 'days'}',
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        CaloriesBars(days: data.days, today: today),
      ],
    );
  }
}

/// One food log row: name, amount and kcal. Tap to edit.
class FoodLogRow extends StatelessWidget {
  const FoodLogRow({super.key, required this.log, this.onTap});
  final FoodLog log;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: Key('food-log-${log.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // "Breakfast · 9:23 pm", then the Filipino name (Allen,
                  // 2026-12-19). The amount shows when the row is opened.
                  Text(
                    [
                      if (log.meal != null) log.meal!.label,
                      NutritionRules.timeText(log.eatenMinute),
                    ].join(' · '),
                    key: Key('food-log-when-${log.id}'),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    log.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${whole(log.totals.kcal)} kcal',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (onTap != null)
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: AppColors.textFaint,
              ),
          ],
        ),
      ),
    );
  }
}

/// Round "+" button (mockup Food Log header).
class AddRoundButton extends StatelessWidget {
  const AddRoundButton({
    super.key,
    required this.onPressed,
    this.label = 'Log food',
  });
  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: AppColors.buttonFill,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: const SizedBox(
            width: 36,
            height: 36,
            child: Icon(Icons.add, size: 22, color: AppColors.text),
          ),
        ),
      ),
    );
  }
}

/// A food's allergen tags (SPEC section 5): a "Contains" line and a
/// "May contain" line, one pill per allergen. Pills are a yellow outline
/// with yellow text (Allen, 2026-12-19); one that matches the user's own
/// allergy is red with a ⚠. No tags: nothing is shown (that is not "safe").
class AllergenPills extends StatelessWidget {
  const AllergenPills({
    super.key,
    required this.allergens,
    this.userAllergens = const {},
  });

  final FoodAllergens allergens;

  /// The user's own allergy codes (profile).
  final Set<String> userAllergens;

  static String label(String code) {
    for (final c in Allergens.all) {
      if (c.value == code) return c.label;
    }
    return code;
  }

  @override
  Widget build(BuildContext context) {
    if (allergens.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (allergens.contains.isNotEmpty)
          _line('Contains', 'contains', allergens.contains),
        if (allergens.contains.isNotEmpty && allergens.mayContain.isNotEmpty)
          const SizedBox(height: 4),
        if (allergens.mayContain.isNotEmpty)
          _line('May contain', 'may-contain', allergens.mayContain),
      ],
    );
  }

  Widget _line(String title, String key, List<String> codes) => Wrap(
    key: Key('allergens-$key'),
    spacing: 5,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        title,
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      for (final code in codes) _pill(code, userAllergens.contains(code)),
    ],
  );

  Widget _pill(String code, bool mine) {
    final color = mine ? AppColors.error : AppColors.allergen;
    return Container(
      key: Key('allergen-$code${mine ? '-mine' : ''}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color, width: 1.2),
      ),
      child: Text(
        '${mine ? '⚠ ' : ''}${label(code)}',
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Breakfast · Lunch · Dinner · Snack pills (step 2.7e). Selected: white
/// outline and white text, like every choice pill in the app.
class MealPills extends StatelessWidget {
  const MealPills({super.key, required this.selected, required this.onPick});

  /// Empty only for an old log made before meals existed.
  final Meal? selected;
  final ValueChanged<Meal> onPick;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final m in Meal.values) ...[
          if (m != Meal.values.first) const SizedBox(width: 6),
          Expanded(
            child: PillChoice(
              key: Key('meal-${m.code}'),
              label: m.label,
              selected: m == selected,
              height: 40,
              fontSize: 12.5,
              sidePadding: 4,
              onTap: () => onPick(m),
            ),
          ),
        ],
      ],
    );
  }
}

/// View Log's "Filter Meals: All ▾" pill (Allen, 2026-12-19). Tap to pick
/// All, Breakfast, Lunch, Dinner or Snack; null = All.
class MealFilterPill extends StatelessWidget {
  const MealFilterPill({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final Meal? value;
  final ValueChanged<Meal?> onChanged;

  @override
  Widget build(BuildContext context) {
    // The menu needs a value for "All", so it uses '' for it.
    return PopupMenuButton<String>(
      key: const Key('meal-filter'),
      tooltip: 'Filter meals',
      // Black menu so the dark choice pills show as pills.
      color: AppColors.background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      position: PopupMenuPosition.under,
      onSelected: (code) => onChanged(Meal.fromCode(code)),
      itemBuilder: (context) => [
        for (final (code, label) in [
          ('', 'All'),
          for (final m in Meal.values) (m.code, m.label),
        ])
          PopupMenuItem<String>(
            key: Key('meal-filter-${code.isEmpty ? 'all' : code}'),
            value: code,
            child: _MenuPill(
              label: label,
              selected: (value?.code ?? '') == code,
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        decoration: const ShapeDecoration(
          gradient: AppColors.cardGradient,
          shape: StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Filter Meals: ${value?.label ?? 'All'}',
              key: const Key('meal-filter-text'),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 20),
          ],
        ),
      ),
    );
  }
}

/// One choice in the filter menu: a pill, white outline when chosen.
class _MenuPill extends StatelessWidget {
  const _MenuPill({required this.label, required this.selected});
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 130,
      padding: const EdgeInsets.symmetric(vertical: 7),
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        gradient: selected ? null : AppColors.cardGradient,
        shape: selected
            ? const StadiumBorder(side: AppColors.pillOutline)
            : const StadiumBorder(),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
      ),
    );
  }
}
