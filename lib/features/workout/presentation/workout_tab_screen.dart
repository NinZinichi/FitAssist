import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../data/workout_providers.dart';
import '../domain/workout_controller.dart';
import '../domain/workout_models.dart';
import '../domain/workout_rules.dart';
import 'widgets/workout_cards.dart';

/// Workout tab (mockup 09): this week's count, Workout Overview, the This
/// Week strip with check marks (calendar button), and My Program with the
/// routine that is up next.
class WorkoutTabScreen extends ConsumerStatefulWidget {
  const WorkoutTabScreen({super.key});

  @override
  ConsumerState<WorkoutTabScreen> createState() => _WorkoutTabScreenState();
}

class _WorkoutTabScreenState extends ConsumerState<WorkoutTabScreen> {
  @override
  void initState() {
    super.initState();
    final controller = ref.read(workoutControllerProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(workoutControllerProvider);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final program = controller.program;
        final plan = controller.plan;
        return Scaffold(
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: controller.refresh,
              child: ListView(
                key: const Key('workout-tab'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                children: [
                  Row(
                    children: [
                      const Icon(Icons.fitness_center, size: 24),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Workout',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                      if (program?.ready == true) _WeekCountPill(plan: plan),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (program == null)
                    _Loading(controller: controller)
                  else if (!program.ready)
                    InfoCard(
                      key: const Key('workout-needs-profile'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Finish your fitness profile',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Your routine depends on your fitness level and '
                            'equipment.',
                            style: TextStyle(color: AppColors.textMuted),
                          ),
                          const SizedBox(height: 14),
                          GradientButton(
                            label: 'Start',
                            onPressed: () =>
                                context.push(AppRoutes.completeProfile),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    WorkoutOverviewCard(overview: controller.overview),
                    const SizedBox(height: 14),
                    _ThisWeekCard(controller: controller),
                    const SizedBox(height: 14),
                    _MyProgramCard(controller: controller, plan: plan),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.controller});
  final WorkoutController controller;

  @override
  Widget build(BuildContext context) {
    final error = controller.error;
    if (error == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return InfoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            error,
            key: const Key('workout-error'),
            style: const TextStyle(color: AppColors.error),
          ),
          const SizedBox(height: 12),
          SecondaryButton(label: 'Try Again', onPressed: controller.refresh),
        ],
      ),
    );
  }
}

/// "2 of 4 this week" (workouts done this week, Sunday to Saturday).
class _WeekCountPill extends StatelessWidget {
  const _WeekCountPill({required this.plan});
  final TodayPlan plan;

  @override
  Widget build(BuildContext context) {
    final days = plan.daysPerWeek;
    final text = days == null
        ? '${plan.doneThisWeek} this week'
        : '${plan.doneThisWeek} of $days this week';
    return Container(
      key: const Key('week-count'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.text,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.background,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Sunday to Saturday: each day's plan (R1, R2, Rest) and a check mark on
/// days with a workout.
class _ThisWeekCard extends StatelessWidget {
  const _ThisWeekCard({required this.controller});
  final WorkoutController controller;

  @override
  Widget build(BuildContext context) {
    final today = controller.today;
    final start = WorkoutRules.weekStart(today);
    return InfoCard(
      key: const Key('this-week'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'This Week',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              Material(
                color: AppColors.buttonFill,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  key: const Key('open-calendar'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => context.push(AppRoutes.workoutCalendar),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.calendar_month,
                      size: 18,
                      semanticLabel: 'Open calendar',
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: _DayCell(
                    day: start.add(Duration(days: i)),
                    today: today,
                    log: _logOn(start.add(Duration(days: i))),
                    plan: controller.program?.plannedDay(
                      start.add(Duration(days: i)),
                    ),
                    onTap: (log) =>
                        showWorkoutDetails(context, controller, log),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  WorkoutLog? _logOn(DateTime day) {
    for (final l in controller.weekLogs) {
      if (WorkoutRules.sameDay(l.date, day)) return l;
    }
    return null;
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.today,
    required this.log,
    required this.plan,
    required this.onTap,
  });

  final DateTime day;
  final DateTime today;
  final WorkoutLog? log;

  /// That weekday's planned routine day (null = rest day).
  final int? plan;
  final void Function(WorkoutLog log) onTap;

  @override
  Widget build(BuildContext context) {
    final isToday = WorkoutRules.sameDay(day, today);
    final done = log != null;
    // A done day shows the routine really done; others show the plan.
    final label = planLabel(done ? log!.dayNumber : plan);
    return InkWell(
      key: Key('week-day-${day.day}'),
      borderRadius: BorderRadius.circular(14),
      onTap: done ? () => onTap(log!) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isToday ? AppColors.buttonFill : null,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              // S M T W TH F S (Allen, 2026-12-19).
              const ['S', 'M', 'T', 'W', 'TH', 'F', 'S'][day.weekday % 7],
              style: TextStyle(
                fontSize: 11,
                color: isToday ? AppColors.text : AppColors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            CheckCircle(done: done, size: 30),
            const SizedBox(height: 4),
            Text(
              label,
              key: Key('week-plan-${day.day}'),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: label == 'Rest' ? AppColors.textFaint : AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Green circle with a check mark (workout done) or an empty dark circle.
class CheckCircle extends StatelessWidget {
  const CheckCircle({super.key, required this.done, this.size = 30});
  final bool done;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: done ? AppColors.success : AppColors.track,
    ),
    child: done
        ? Icon(
            Icons.check,
            size: size * 0.55,
            color: AppColors.background,
            semanticLabel: 'Workout done',
          )
        : null,
  );
}

/// Mockup "MY PROGRAM": the routine up next and a View button.
class _MyProgramCard extends StatelessWidget {
  const _MyProgramCard({required this.controller, required this.plan});
  final WorkoutController controller;
  final TodayPlan plan;

  @override
  Widget build(BuildContext context) {
    final program = controller.program!;
    // Today's routine while it can still be done today; otherwise the next
    // training day's.
    final forToday =
        plan.state == PlanState.ready || plan.state == PlanState.inProgress;
    final next = forToday ? plan.todayRoutine : plan.upcoming?.routine;
    final when = forToday
        ? 'Today'
        : plan.upcoming == null
        ? 'Up next'
        : 'Next: ${dayName(plan.upcoming!.date, controller.today)}';
    final days = program.daysPerWeek;
    return InfoCard(
      key: const Key('my-program'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'MY PROGRAM',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              if (days != null) InfoChip('$days days / week'),
            ],
          ),
          const SizedBox(height: 12),
          if (next == null)
            const Text(
              'No routine was found for your level and equipment.',
              style: TextStyle(color: AppColors.textMuted),
            )
          else ...[
            Text(
              when,
              key: const Key('program-when'),
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12.5,
              ),
            ),
            Text(
              routineOf(next, plan.routineCount),
              key: const Key('program-next'),
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            if (next.title != null)
              Text(next.title!, style: const TextStyle(fontSize: 13.5)),
            const SizedBox(height: 4),
            Text(
              programLabel(program.level, program.equipment),
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                InfoChip(
                  next.lines.length == 1
                      ? '1 exercise'
                      : '${next.lines.length} exercises',
                ),
                InfoChip('${next.totalSets} sets'),
              ],
            ),
            const SizedBox(height: 10),
            _PlanLine(controller: controller, plan: plan),
          ],
          const SizedBox(height: 14),
          _WhiteButton(
            key: const Key('view-program'),
            label: 'View  →',
            onPressed: () => context.push(AppRoutes.workoutProgram),
          ),
        ],
      ),
    );
  }
}

/// One line under "Up next" that says what today allows.
class _PlanLine extends StatelessWidget {
  const _PlanLine({required this.controller, required this.plan});
  final WorkoutController controller;
  final TodayPlan plan;

  @override
  Widget build(BuildContext context) {
    final (String text, Color color) = switch (plan.state) {
      PlanState.inProgress => (
        'You have a workout in progress.',
        AppColors.accent,
      ),
      PlanState.doneToday => ('Workout done today ✓', AppColors.success),
      PlanState.restDay => (
        'Today is a rest day in your schedule.',
        AppColors.textMuted,
      ),
      _ => ('Ready to start today.', AppColors.textMuted),
    };
    return Text(
      text,
      key: const Key('program-state'),
      style: TextStyle(color: color, fontSize: 12.5),
    );
  }
}

/// Mockup's plain white pill button (black text, no outline).
class _WhiteButton extends StatelessWidget {
  const _WhiteButton({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.text,
    shape: const StadiumBorder(),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onPressed,
      child: SizedBox(
        height: 52,
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.background,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
        ),
      ),
    ),
  );
}
