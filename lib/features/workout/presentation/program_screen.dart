import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/gradient_text.dart';
import '../../profile/presentation/widgets/profile_widgets.dart';
import '../data/workout_providers.dart';
import 'widgets/workout_cards.dart';

/// My Program: every routine of the user's level and equipment. Any can
/// be looked at; only the one up next can be started (routines repeat in
/// order, no weekday schedule).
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
        final nextDay = program?.nextRoutine?.dayNumber;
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
                  [
                    programLabel(program?.level, program?.equipment),
                    if (routines.length > 1)
                      'Routines repeat in order: '
                          '${[for (final r in routines) r.dayNumber].join(' → ')} → '
                          '${routines.first.dayNumber}',
                  ].join('\n'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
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
                                      const LevelBadge('Up Next'),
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
