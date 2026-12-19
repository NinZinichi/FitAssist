import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/gradient_text.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../data/workout_providers.dart';
import '../domain/workout_models.dart';
import '../domain/workout_rules.dart';
import 'widgets/workout_cards.dart';

/// My Program: the coming 7 days of the program (Day 1-7 in order; a
/// skipped workout day waits, Allen 2026-12-19) and every routine of the
/// user's level and equipment. Any routine can be looked at; only today's
/// can be started.
class ProgramScreen extends ConsumerWidget {
  const ProgramScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(workoutControllerProvider);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final program = controller.program;
        final routines = program?.routines ?? const [];
        final today = controller.today;
        final nextDay = program?.routineOn(today, today)?.dayNumber;
        WorkoutLog? todayLog;
        for (final l in controller.weekLogs) {
          if (WorkoutRules.sameDay(l.date, today)) todayLog = l;
        }
        return Scaffold(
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
                const GradientText(
                  'My Program',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  programLabel(program?.level, program?.equipment),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                if (program != null && program.hasSchedule) ...[
                  const SizedBox(height: 14),
                  InfoCard(
                    key: const Key('program-week'),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Next 7 days',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'A skipped workout day waits for you, so these '
                          'dates move if you skip one.',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final d in program.coming(today))
                          _ComingDay(
                            plan: d,
                            today: today,
                            doneLog:
                                WorkoutRules.sameDay(d.date, today) &&
                                    todayLog != null
                                ? todayLog
                                : null,
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                for (final r in routines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: InfoCard(
                      key: Key('routine-card-${r.dayNumber}'),
                      onTap: () =>
                          context.push(AppRoutes.workoutRoutine(r.dayNumber)),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: r.dayNumber == nextDay
                                  ? AppColors.text
                                  : AppColors.buttonFill,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              '${r.dayNumber}',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: r.dayNumber == nextDay
                                    ? AppColors.background
                                    : AppColors.text,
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
                                      r.name,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (r.dayNumber == nextDay)
                                      const LevelBadge('Today'),
                                  ],
                                ),
                                if (r.title != null)
                                  Text(
                                    r.title!,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                const SizedBox(height: 3),
                                Text(
                                  r.sizeLabel,
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One row of "Next 7 days": "Today" / "Sun 20", "Day 6", then
/// "Routine 1" or "Rest"; today's finished workout shows "done ✓".
class _ComingDay extends StatelessWidget {
  const _ComingDay({required this.plan, required this.today, this.doneLog});
  final PlannedDay plan;
  final DateTime today;
  final WorkoutLog? doneLog;

  @override
  Widget build(BuildContext context) {
    final isToday = WorkoutRules.sameDay(plan.date, today);
    final done = doneLog;
    final step = done?.programDay ?? plan.step;
    final what = done != null
        ? 'Routine ${done.dayNumber} · done ✓'
        : plan.routine?.name ?? 'Rest';
    final rest = done == null && plan.routine == null;
    return Container(
      key: Key('program-day-${plan.date.day}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isToday ? AppColors.text : AppColors.buttonFill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: isToday ? AppColors.background : AppColors.text,
          fontSize: 13,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 76,
              child: Text(
                isToday ? 'Today' : DateFormat('EEE d').format(plan.date),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            SizedBox(
              width: 56,
              child: Text(
                'Day $step',
                key: Key('program-step-${plan.date.day}'),
                style: TextStyle(
                  color: isToday ? AppColors.background : AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: Text(
                what,
                key: Key('program-what-${plan.date.day}'),
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: isToday
                      ? AppColors.background
                      : rest
                      ? AppColors.textFaint
                      : AppColors.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
