import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../data/workout_providers.dart';
import '../domain/workout_controller.dart';
import '../domain/workout_models.dart';
import '../domain/workout_rules.dart';
import 'widgets/workout_cards.dart';

/// My Program (Allen's mockup, 2026-12-19): the program round in order,
/// a card per workout day ("DAY 1" ... "DAY 3", rest days not counted) and
/// a plain gray strip per rest day. Only the "Up Next" day can be started,
/// and only when it is today; every other day can only be viewed.
class ProgramScreen extends ConsumerWidget {
  const ProgramScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(workoutControllerProvider);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final program = controller.program;
        return GlowScaffold(
          body: SafeArea(
            child: ListView(
              key: const Key('program-list'),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                Row(
                  children: [
                    BackPill(onPressed: () => context.pop()),
                    const Spacer(),
                    if (program?.daysPerWeek != null)
                      InfoChip('${program!.daysPerWeek} days / week'),
                  ],
                ),
                const SizedBox(height: 18),
                const Text(
                  'My Program',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  programLabel(program?.level, program?.equipment),
                  style: const TextStyle(
                    color: AppColors.glowTextMuted,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                if (program != null && program.hasSchedule)
                  for (var step = 1; step <= 7; step++)
                    if (program.schedule[step] == null)
                      _RestStrip(step: step)
                    else
                      _DayCard(controller: controller, step: step),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A rest day: a plain gray strip, no outline (Allen, 2026-12-19).
class _RestStrip extends StatelessWidget {
  const _RestStrip({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) => Container(
    key: Key('program-rest-$step'),
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    decoration: BoxDecoration(
      color: AppColors.glowTrack,
      borderRadius: BorderRadius.circular(14),
    ),
    child: const Text(
      'Rest Day',
      style: TextStyle(
        color: AppColors.glowTextMuted,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// One workout day: number, "DAY n", the routine's title, its size (or
/// the real minutes and kcal once done) and Start / View.
class _DayCard extends StatelessWidget {
  const _DayCard({required this.controller, required this.step});
  final WorkoutController controller;
  final int step;

  @override
  Widget build(BuildContext context) {
    final program = controller.program!;
    final plan = controller.plan;
    final today = controller.today;
    final routine = program.routineByDay(program.schedule[step]);
    final number = program.workoutNumber(step)!;
    final upNext = step == program.programDay;
    // Skipped workout days wait, so every day before the next one in this
    // round is done.
    final done = step < program.programDay;
    WorkoutLog? log;
    if (done) {
      for (final l in controller.weekLogs) {
        if (l.programDay == step) log = l;
      }
    }
    final canStart = upNext && plan.state == PlanState.ready;
    final inSession = upNext && plan.state == PlanState.inProgress;

    // When the next day is not today: "Tomorrow" / "Monday".
    String? when;
    final u = plan.upcoming;
    if (upNext &&
        u != null &&
        (plan.state == PlanState.restDay ||
            plan.state == PlanState.doneToday)) {
      when = dayName(u.date, today);
    }

    void open({required bool view}) => context.push(
      AppRoutes.workoutRoutine(
        routine!.dayNumber,
        workoutDay: number,
        view: view,
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InfoCard(
        key: Key('program-day-$number'),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: upNext ? AppColors.text : AppColors.pillFill,
                    border: upNext
                        ? null
                        : const Border.fromBorderSide(AppColors.pillLine),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '$number',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: upNext ? AppColors.background : AppColors.text,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'DAY $number',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (upNext)
                            const LevelBadge(
                              'Up Next',
                              key: Key('program-up-next'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        routine?.title ?? 'Full Body',
                        style: const TextStyle(
                          color: AppColors.glowTextMuted,
                          fontSize: 12.5,
                        ),
                      ),
                      if (when != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            when,
                            key: Key('program-when-$number'),
                            style: const TextStyle(
                              color: AppColors.accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (done)
                        const InfoChip('Done ✓', key: Key('program-done')),
                      if (done && log != null) ...[
                        InfoChip(
                          minutesText(log.duration),
                          icon: Icons.schedule,
                        ),
                        InfoChip(
                          '${kcalText(log.caloriesBurned)} kcal',
                          icon: Icons.local_fire_department,
                        ),
                      ],
                      if (!done && routine != null) ...[
                        InfoChip('${routine.lines.length} Exercises'),
                        InfoChip('${routine.totalSets} sets'),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (routine != null)
                  _CardButton(
                    key: Key(
                      canStart || inSession
                          ? 'program-start-$number'
                          : 'program-view-$number',
                    ),
                    label: canStart
                        ? 'Start'
                        : inSession
                        ? 'Continue'
                        : 'View',
                    filled: canStart || inSession,
                    onTap: inSession
                        ? () => context.push(AppRoutes.workoutSession)
                        : () => open(view: !canStart),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Start" (white) or "View" (dark) on a day card; no outline.
class _CardButton extends StatelessWidget {
  const _CardButton({
    super.key,
    required this.label,
    required this.filled,
    required this.onTap,
  });
  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: filled ? AppColors.text : AppColors.pillFill,
    shape: StadiumBorder(side: filled ? BorderSide.none : AppColors.pillLine),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14,
            color: filled ? AppColors.background : AppColors.text,
          ),
        ),
      ),
    ),
  );
}
