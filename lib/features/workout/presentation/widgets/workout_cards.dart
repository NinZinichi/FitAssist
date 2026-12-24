import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/card_outline.dart';
import '../../../../core/utils/dumbbell_plates.dart';
import '../../../../core/widgets/glow_background.dart';
import '../../../../core/widgets/gradient_button.dart';
import '../../../../core/widgets/popup.dart';
import '../../../onboarding/domain/body_math.dart';
import '../../../onboarding/domain/onboarding_options.dart';
import '../../../profile/presentation/widgets/profile_widgets.dart';
import '../../domain/workout_controller.dart';
import '../../domain/workout_models.dart';
import '../../domain/workout_rules.dart';
import 'plan_shine.dart';

final _whole = NumberFormat('#,##0');

String kcalText(double kcal) => _whole.format(kcal.round());

/// "2 dumbbells · 5 kg" / "1 dumbbell · 5 kg": the weight is always per
/// dumbbell (Allen, 2026-12-19: no "each"). Without a count: "5 kg".
String dumbbellText(int? count, double kg) {
  final w = '${DumbbellPlates.kg(kg)} kg';
  if (count == null) return w;
  return '$count ${count == 1 ? 'dumbbell' : 'dumbbells'} · $w';
}

/// "2 dumbbells" (routine list).
String dumbbellCountText(int count) =>
    '$count ${count == 1 ? 'dumbbell' : 'dumbbells'}';

/// "28 min" (real time spent).
String minutesText(Duration d) => '${d.inMinutes} min';

/// "Beginner • Bodyweight".
String programLabel(String? level, String? equipment) => [
  labelOf(FitnessLevels.all, level),
  labelOf(Equipments.all, equipment),
].where((s) => s.isNotEmpty).join(' • ');

/// "Routine 2 of 3" (just "Routine 1" when there is only one, or when the
/// number does not fit, e.g. routine 5 in a program of 3).
String routineOf(Routine r, int count) =>
    count > 1 && r.dayNumber <= count ? '${r.name} of $count' : r.name;

/// Why there is no routine at all.
String noRoutineText(WorkoutProgram? program) => program?.nothingLeft ?? false
    ? 'Every exercise in your program was left out for your pain areas.'
    : 'No routine was found for your level and equipment.';

/// "Tomorrow" or the weekday name ("Monday") of a coming day.
String dayName(DateTime day, DateTime today) {
  final tomorrow = DateTime.utc(today.year, today.month, today.day + 1);
  if (day.year == tomorrow.year &&
      day.month == tomorrow.month &&
      day.day == tomorrow.day) {
    return 'Tomorrow';
  }
  return DateFormat('EEEE').format(day);
}

/// "Next: Monday, Routine 2" (null when there is no coming training day).
String? nextText(TodayPlan plan, DateTime today) {
  final u = plan.upcoming;
  if (u == null) return null;
  // "Next: Monday, Day 2" (Allen, 2026-12-19: days, not routines).
  final n = plan.upcomingNumber;
  return 'Next: ${dayName(u.date, today)}, '
      '${n == null ? u.routine.name : 'Day $n'}';
}

/// Short label of a weekday's plan: "R1" or "Rest".
String planLabel(int? dayNumber) => dayNumber == null ? 'Rest' : 'R$dayNumber';

/// Small rounded chip, no outline (e.g. "13 exercises").
class InfoChip extends StatelessWidget {
  const InfoChip(this.text, {super.key, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.pillFill,
      border: const Border.fromBorderSide(AppColors.pillLine),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: AppColors.text),
          const SizedBox(width: 5),
        ],
        Text(
          text,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

/// Mockup "Today's plan" card (Home): the real next routine and its
/// Start button, or today's state (in progress, done, rest day).
class TodayPlanCard extends StatelessWidget {
  const TodayPlanCard({super.key, required this.controller});
  final WorkoutController controller;

  @override
  Widget build(BuildContext context) {
    final plan = controller.plan;
    final next = plan.next;
    final children = <Widget>[];
    String label = "Today's plan";
    String title;
    String? subtitle;
    String? meta;
    Widget? button;

    switch (plan.state) {
      case PlanState.needsProfile:
        title = 'Finish your fitness profile';
        subtitle = 'Then your routine appears here.';
      case PlanState.noRoutine:
        title = 'No routine yet';
        subtitle = noRoutineText(controller.program);
      case PlanState.inProgress:
        final s = controller.session!;
        label = 'Workout in progress';
        title = plan.todayNumber == null
            ? s.routine.name
            : 'Day ${plan.todayNumber}';
        subtitle = s.routine.title;
        meta =
            'Exercise ${s.step.order} of ${s.exerciseCount} • '
            'Set ${s.step.setNumber} of ${s.step.line.sets}';
        button = GradientButton(
          key: const Key('continue-workout'),
          label: 'Continue workout',
          onPressed: () => context.push(AppRoutes.workoutSession),
        );
      case PlanState.doneToday:
        final log = plan.todayLog!;
        title = 'Workout done today ✓';
        subtitle =
            '${minutesText(log.duration)} • '
            '${kcalText(log.caloriesBurned)} kcal burned';
        meta = nextText(plan, controller.today);
      case PlanState.restDay:
        title = 'Rest day';
        subtitle = 'No workout today in your program.';
        meta = nextText(plan, controller.today);
      case PlanState.ready:
        // "Day 1" instead of "Routine 1 of 2" (Allen, 2026-12-19).
        title = plan.todayNumber == null
            ? routineOf(next!, plan.routineCount)
            : 'Day ${plan.todayNumber}';
        subtitle = next!.title;
        meta = next.sizeLabel;
        button = GradientButton(
          key: const Key('start-workout'),
          label: 'Start workout',
          onPressed: () =>
              context.push(AppRoutes.workoutRoutine(next.dayNumber)),
        );
    }

    children.addAll([
      Text(
        label,
        style: TextStyle(
          color: GlowBackground.mutedOf(context),
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        title,
        key: const Key('plan-title'),
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          height: 1.15,
        ),
      ),
      if (subtitle != null && subtitle.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(
          subtitle,
          key: const Key('plan-subtitle'),
          style: const TextStyle(color: AppColors.text, fontSize: 13.5),
        ),
      ],
      if (meta != null) ...[
        const SizedBox(height: 6),
        Text(
          meta,
          key: const Key('plan-meta'),
          style: TextStyle(
            color: GlowBackground.mutedOf(context),
            fontSize: 12.5,
          ),
        ),
      ],
      if (button != null) ...[const SizedBox(height: 14), button],
    ]);

    return CardOutline(
      radius: 22,
      child: DecoratedBox(
        key: const Key('today-plan-card'),
        decoration: BoxDecoration(
          gradient: AppColors.featureCardGradient,
          borderRadius: BorderRadius.circular(22),
        ),
        child: PlanShine(
          // Only when there is a workout to start.
          active: plan.state == PlanState.ready,
          radius: 22,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// Mockup "Workout Overview" card: this week's workouts, kcal burned and
/// minutes (real data from the workout log; 0 when there are none).
class WorkoutOverviewCard extends StatelessWidget {
  const WorkoutOverviewCard({super.key, required this.overview});
  final WeekOverview overview;

  @override
  Widget build(BuildContext context) {
    return InfoCard(
      key: const Key('workout-overview'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Workout Overview',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          Text(
            'This week (Sunday to Saturday)',
            style: TextStyle(
              color: GlowBackground.faintOf(context),
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              children: [
                _Stat(
                  key: const Key('overview-workouts'),
                  value: '${overview.workouts}',
                  label: overview.workouts == 1 ? 'Workout' : 'Workouts',
                ),
                const VerticalDivider(color: AppColors.divider, width: 1),
                _Stat(
                  key: const Key('overview-kcal'),
                  value: kcalText(overview.calories),
                  label: 'Calories Burned',
                  icon: Icons.local_fire_department,
                ),
                const VerticalDivider(color: AppColors.divider, width: 1),
                _Stat(
                  key: const Key('overview-minutes'),
                  value: '${overview.minutes}',
                  label: 'Mins',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.value, required this.label, this.icon});
  final String value;
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        // Shrinks a little on a small phone or with big letters.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 12, color: AppColors.errorLine),
                  const SizedBox(width: 3),
                ],
                Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(color: AppColors.accent, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// One workout's details (from the calendar): date, routine, time,
/// calories and every set. No delete (Allen, 2026-12-18).
Future<void> showWorkoutDetails(
  BuildContext context,
  WorkoutController controller,
  WorkoutLog log,
) {
  return Popup.sheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _WorkoutDetails(controller: controller, log: log),
  );
}

class _WorkoutDetails extends StatefulWidget {
  const _WorkoutDetails({required this.controller, required this.log});
  final WorkoutController controller;
  final WorkoutLog log;

  @override
  State<_WorkoutDetails> createState() => _WorkoutDetailsState();
}

class _WorkoutDetailsState extends State<_WorkoutDetails> {
  late final Future<List<WorkoutSetRecord>> _sets = widget.controller.repo
      .setsOf(widget.log.id);

  @override
  Widget build(BuildContext context) {
    final log = widget.log;
    final time = DateFormat('h:mm a');
    final manila = const Duration(hours: 8);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        key: const Key('workout-details'),
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        children: [
          Text(
            DateFormat('EEEE, MMMM d, y').format(log.date),
            style: const TextStyle(
              color: AppColors.glowTextMuted,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            log.dayLabel,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          if (log.routineTitle != null)
            Text(log.routineTitle!, style: const TextStyle(fontSize: 13.5)),
          const SizedBox(height: 4),
          Text(
            programLabel(log.level, log.equipment),
            style: const TextStyle(
              color: AppColors.glowTextMuted,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              InfoChip(
                '${time.format(log.startedAt.add(manila))} – '
                '${time.format(log.completedAt.add(manila))}',
                icon: Icons.schedule,
              ),
              InfoChip(minutesText(log.duration)),
              InfoChip(
                '${kcalText(log.caloriesBurned)} kcal',
                icon: Icons.local_fire_department,
              ),
              InfoChip('${BodyMath.trim1(log.weightKg)} kg body weight'),
            ],
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<WorkoutSetRecord>>(
            future: _sets,
            builder: (context, snap) {
              if (snap.hasError) {
                return const Text(
                  'The sets could not be loaded. Check your internet.',
                  style: TextStyle(color: AppColors.error),
                );
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final g in _group(snap.data!)) _setRow(g)],
              );
            },
          ),
        ],
      ),
    );
  }

  List<List<WorkoutSetRecord>> _group(List<WorkoutSetRecord> sets) {
    final groups = <int, List<WorkoutSetRecord>>{};
    for (final s in sets) {
      groups.putIfAbsent(s.position, () => []).add(s);
    }
    return groups.values.toList();
  }

  Widget _setRow(List<WorkoutSetRecord> g) {
    final first = g.first;
    final unit = first.unit == 'seconds'
        ? 's'
        : first.perSide == null
        ? 'reps'
        : 'reps each ${first.perSide}';
    // "12, 12, 10 reps" or "10 reps @ 5 kg, 10 reps @ 5 kg"
    final withKg = g.any((s) => s.dumbbellKg != null);
    final text = withKg
        ? g
              .map(
                (s) => s.dumbbellKg == null
                    ? '${s.value} $unit'
                    : '${s.value} $unit · '
                          '${s.dumbbellCount == null ? '' : '${s.dumbbellCount} × '}'
                          '${DumbbellPlates.kg(s.dumbbellKg!)} kg',
              )
              .join(', ')
        : '${g.map((s) => s.value).join(', ')} $unit';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            first.exerciseName,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          Text(
            text,
            style: const TextStyle(
              color: AppColors.glowTextMuted,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}
