import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../nutrition/data/nutrition_providers.dart';
import '../../nutrition/domain/nutrition_controller.dart';
import '../../nutrition/domain/nutrition_models.dart';
import '../../nutrition/domain/nutrition_rules.dart';
import '../../nutrition/presentation/widgets/meal_widgets.dart';
import '../../onboarding/domain/onboarding_options.dart';
import '../../profile/data/profile_providers.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../../workout/data/workout_providers.dart';
import '../../workout/domain/workout_controller.dart';
import '../../workout/domain/workout_models.dart';
import '../../workout/presentation/widgets/workout_cards.dart';
import '../data/report_providers.dart';
import '../domain/report_data.dart';
import '../domain/report_pdf.dart';

/// A made PDF on its way to the preview screen.
class ReportPdfFile {
  const ReportPdfFile(this.bytes, this.fileName, this.days);
  final Uint8List bytes;
  final String fileName;
  final int days;
}

/// The Reports tab (SPEC section 7, step 2.8; mockup 12 for colors and
/// layout): Day | Week | Month with ‹ › arrows (never past today, not
/// before sign-up), the Workouts and Food Intake cards, the workout
/// breakdown (newest first, Total last), the average macros and Export
/// PDF Report (last 7 or 30 days).
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late final NutritionController _nutrition;
  late final WorkoutController _workouts;

  /// Opens on Week (Allen, 2026-12-20).
  Period _period = Period.week;
  late DateTime _anchor;
  Future<ReportData>? _data;
  int _foodVersion = -1;
  List<WorkoutLog>? _workoutLogs;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _nutrition = ref.read(nutritionControllerProvider);
    _workouts = ref.read(workoutControllerProvider);
    _anchor = _nutrition.today;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  void _load() {
    _foodVersion = _nutrition.version;
    _workoutLogs = _workouts.weekLogs;
    final (from, to) = NutritionRules.range(_period, _anchor);
    final f = ref
        .read(reportLoaderProvider)
        .load(
          from: from,
          to: to,
          today: _nutrition.today,
          firstDay: _nutrition.firstDay,
        );
    setState(() {
      _data = f;
    });
  }

  /// Loads again after a food change or a finished workout.
  void _reloadIfChanged() {
    if (_data == null) return;
    if (_nutrition.version != _foodVersion ||
        !identical(_workouts.weekLogs, _workoutLogs)) {
      _foodVersion = _nutrition.version;
      _workoutLogs = _workouts.weekLogs;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
  }

  void _setPeriod(Period p) {
    _period = p;
    _anchor = _nutrition.today;
    _load();
  }

  void _move(int steps) {
    _anchor = NutritionRules.move(_period, _anchor, steps);
    _load();
  }

  bool get _canGoBack {
    final first = _nutrition.firstDay;
    if (first == null) return true;
    final (from, _) = NutritionRules.range(_period, _anchor);
    return from.isAfter(first);
  }

  bool get _canGoNext =>
      !NutritionRules.isLatest(_period, _anchor, _nutrition.today);

  Future<void> _export() async {
    final days = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _PdfDaysSheet(),
    );
    if (days == null || !mounted) return;
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final now = _nutrition.now();
      final today = _nutrition.today;
      final (from, to) = ReportRules.lastDays(days, today);
      final data = await ref
          .read(reportLoaderProvider)
          .load(
            from: from,
            to: to,
            today: today,
            firstDay: _nutrition.firstDay,
          );
      // The newest name, weight and allergies go in the PDF.
      final profile = ref.read(profileControllerProvider);
      await profile.refresh();
      final bytes = await ReportPdf.build(
        data: data,
        profile: profile.profile,
        days: days,
        now: now,
      );
      if (!mounted) return;
      await context.push(
        AppRoutes.reportPdf,
        extra: ReportPdfFile(bytes, ReportPdf.fileName(days, today), days),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not make the PDF. $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([_nutrition, _workouts, profile]),
          builder: (context, _) {
            _reloadIfChanged();
            final today = _nutrition.today;
            final p = profile.profile;
            final subtitle = [
              if (p != null && p.fullName.trim().isNotEmpty) p.fullName.trim(),
              if (p?.goal != null) labelOf(Goals.all, p!.goal),
            ].join(' • ');
            return ListView(
              key: const Key('reports-screen'),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                const Row(
                  children: [
                    Icon(Icons.bar_chart, size: 24),
                    SizedBox(width: 10),
                    Text(
                      'Reports',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    key: const Key('report-subtitle'),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                PeriodToggle(
                  value: _period,
                  onChanged: _setPeriod,
                  keyPrefix: 'report',
                ),
                const SizedBox(height: 6),
                PeriodArrows(
                  label: periodLabel(_period, _anchor, today),
                  onBack: _canGoBack ? () => _move(-1) : null,
                  onNext: _canGoNext ? () => _move(1) : null,
                  keyPrefix: 'report',
                ),
                const SizedBox(height: 8),
                FutureBuilder<ReportData>(
                  future: _data,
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
                              onPressed: _load,
                              child: const Text('Try Again'),
                            ),
                          ],
                        ),
                      );
                    }
                    final d = snap.data;
                    if (d == null ||
                        snap.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.all(30),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    return _ReportBody(
                      data: d,
                      period: _period,
                      controller: _workouts,
                      periodText: periodLabel(_period, _anchor, today),
                    );
                  },
                ),
                const SizedBox(height: 18),
                GradientButton(
                  key: const Key('report-export'),
                  label: 'Export PDF Report',
                  icon: Icons.picture_as_pdf_outlined,
                  busy: _exporting,
                  onPressed: _exporting ? null : _export,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// "in this day" / "this week" / "this month".
String _when(Period p) => switch (p) {
  Period.day => 'in this day',
  Period.week => 'this week',
  Period.month => 'this month',
};

/// Plain gray line, no card (empty states, Allen 2026-12-20).
class _GrayLine extends StatelessWidget {
  const _GrayLine(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
    child: Text(
      text,
      style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    ),
  );
}

/// "–" where there is nothing to count (Allen, 2026-12-20), never 0.
const _dash = '–';

class _ReportBody extends StatelessWidget {
  const _ReportBody({
    required this.data,
    required this.period,
    required this.controller,
    required this.periodText,
  });

  final ReportData data;
  final Period period;
  final WorkoutController controller;
  final String periodText;

  @override
  Widget build(BuildContext context) {
    final w = data.hasWorkouts;
    final f = data.hasFood;
    final day = period == Period.day;
    final n = data.workoutCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _StatTile(
                  key: const Key('report-workouts'),
                  label: 'Workouts',
                  value: w ? '$n workout${n == 1 ? '' : 's'}' : _dash,
                  sub: w
                      ? '${whole(data.kcalBurned)} kcal burned · '
                            '${data.minutes} min'
                      : '$_dash kcal burned · $_dash min',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  key: const Key('report-intake'),
                  label: 'Food Intake',
                  value: f ? '${whole(data.intakeKcal)} kcal' : _dash,
                  sub: day
                      ? null
                      : 'Avg ${f ? whole(data.avgKcal) : _dash} kcal / day',
                ),
              ),
            ],
          ),
        ),
        const _Heading('Workout Breakdown'),
        if (!w)
          _GrayLine(
            'No workouts ${_when(period)}.',
            key: const Key('report-no-workouts'),
          )
        else
          WorkoutBreakdownCard(
            data: data,
            controller: controller,
            limit: WorkoutBreakdownCard.shownOnTab,
            onViewAll: () => context.push(
              AppRoutes.reportWorkouts,
              extra: ReportWorkoutsArgs(data, periodText),
            ),
          ),
        _Heading(day ? 'Macros' : 'Average Daily Macros'),
        if (!f)
          _GrayLine(
            'No food logged ${_when(period)}.',
            key: const Key('report-no-food'),
          )
        else
          InfoCard(
            key: const Key('report-macros'),
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Row(
              children: [
                _Macro(
                  'Protein',
                  data.avgProteinG,
                  AppColors.protein,
                  perDay: !day,
                ),
                _Macro('Carbs', data.avgCarbsG, AppColors.carbs, perDay: !day),
                _Macro('Fat', data.avgFatG, AppColors.fat, perDay: !day),
              ],
            ),
          ),
        if (f && !day)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              'Averages count only the ${data.loggedDays} '
              '${data.loggedDays == 1 ? 'day' : 'days'} with food logged.',
              key: const Key('report-avg-note'),
              style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.label,
    required this.value,
    this.sub,
  });

  final String label;
  final String value;
  final String? sub;

  @override
  Widget build(BuildContext context) => InfoCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        if (sub != null) ...[
          const SizedBox(height: 3),
          Text(
            sub!,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    ),
  );
}

class _Macro extends StatelessWidget {
  const _Macro(this.label, this.grams, this.color, {required this.perDay});
  final String label;
  final double grams;
  final Color color;
  final bool perDay;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          perDay ? '${whole(grams)} g / day' : '${whole(grams)} g',
          key: Key('report-macro-${label.toLowerCase()}'),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );
}

/// What the View All Workouts page shows.
class ReportWorkoutsArgs {
  const ReportWorkoutsArgs(this.data, this.periodText);
  final ReportData data;

  /// "Dec 13 – 19", "December 2026".
  final String periodText;
}

/// One row per workout, newest first, then Total (Allen, 2026-12-20).
/// On the Reports tab only the 3 newest show ([limit]); a View All
/// Workouts button inside the card opens the whole list (Allen,
/// 2026-12-20). Total always counts every workout of the period.
class WorkoutBreakdownCard extends StatelessWidget {
  const WorkoutBreakdownCard({
    super.key,
    required this.data,
    required this.controller,
    this.limit,
    this.onViewAll,
  });

  /// Workouts shown on the Reports tab.
  static const shownOnTab = 3;

  final ReportData data;
  final WorkoutController controller;
  final int? limit;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final all = data.workouts;
    final shown = limit == null ? all : all.take(limit!).toList();
    final hidden = all.length - shown.length;
    return InfoCard(
      key: const Key('report-breakdown'),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final l in shown)
            InkWell(
              key: Key('report-workout-${l.id}'),
              borderRadius: BorderRadius.circular(14),
              onTap: () => showWorkoutDetails(context, controller, l),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${DateFormat('EEE, MMM d').format(l.date)} · '
                            '${l.dayLabel}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if ((l.routineTitle ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                l.routineTitle!,
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${whole(l.caloriesBurned)} kcal · '
                      '${minutesText(l.duration)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          const Divider(color: AppColors.divider, height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Total',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  '${whole(data.kcalBurned)} kcal · ${data.minutes} min',
                  key: const Key('report-breakdown-total'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (hidden > 0 && onViewAll != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: Text(
                '$hidden more ${hidden == 1 ? 'workout' : 'workouts'}. '
                'Tap View All Workouts to see all.',
                key: const Key('report-workouts-more'),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Inside the card, like the Food Log's View Log button.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Material(
                color: AppColors.buttonFill,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('report-view-all-workouts'),
                  onTap: onViewAll,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      'View All Workouts',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Export PDF Report: last 7 or 30 days (Allen, 2026-12-20).
class _PdfDaysSheet extends StatelessWidget {
  const _PdfDaysSheet();

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Export PDF Report',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Which days should the PDF cover? Both end today.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 16),
          for (final n in ReportRules.pdfDays) ...[
            SecondaryButton(
              key: Key('report-pdf-$n'),
              label: 'Last $n days',
              onPressed: () => Navigator.pop(context, n),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    ),
  );
}
