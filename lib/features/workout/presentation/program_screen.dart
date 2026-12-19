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
import '../domain/workout_rules.dart';
import 'widgets/workout_cards.dart';

/// My Program: the weekly schedule (Sunday to Saturday) and every routine of
/// the user's level and equipment. Any routine can be looked at; only
/// today's can be started (Allen's schedule table, 2026-12-18).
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
        final nextDay = program?.plannedDay(today);
        final weekStart = WorkoutRules.weekStart(today);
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
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(left: 6, bottom: 8),
                          child: Text(
                            'Your week (repeats every Sunday)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < 7; i++)
                              Expanded(
                                child: _WeekDay(
                                  day: weekStart.add(Duration(days: i)),
                                  plan: program.plannedDay(
                                    weekStart.add(Duration(days: i)),
                                  ),
                                  isToday: i == today.weekday % 7,
                                ),
                              ),
                          ],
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

/// One day of "Your week": "Mon", then "R1" or "Rest"; today is filled.
class _WeekDay extends StatelessWidget {
  const _WeekDay({
    required this.day,
    required this.plan,
    required this.isToday,
  });
  final DateTime day;
  final int? plan;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final label = planLabel(plan);
    return Container(
      key: Key('program-day-${day.weekday}'),
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: isToday ? AppColors.text : AppColors.buttonFill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            DateFormat('E').format(day),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: isToday ? AppColors.background : AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: isToday
                  ? AppColors.background
                  : label == 'Rest'
                  ? AppColors.textFaint
                  : AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
