import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../workout/data/workout_providers.dart';
import 'reports_screen.dart';

/// View All Workouts (Allen, 2026-12-20): every workout of the period on
/// the Reports tab, newest first, then Total. Tap one for its details.
class ReportWorkoutsScreen extends ConsumerWidget {
  const ReportWorkoutsScreen({super.key, required this.args});

  final ReportWorkoutsArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = args.data.workoutCount;
    return GlowScaffold(
      body: SafeArea(
        child: ListView(
          key: const Key('report-workouts-screen'),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            Row(children: [BackPill(onPressed: () => context.pop())]),
            const SizedBox(height: 16),
            const Text(
              'Workout Breakdown',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${args.periodText} · $n ${n == 1 ? 'workout' : 'workouts'}',
              key: const Key('report-workouts-period'),
              style: const TextStyle(
                color: AppColors.glowTextMuted,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 14),
            WorkoutBreakdownCard(
              data: args.data,
              controller: ref.read(workoutControllerProvider),
            ),
          ],
        ),
      ),
    );
  }
}
