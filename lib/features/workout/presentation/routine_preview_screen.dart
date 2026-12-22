import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/gradient_text.dart';
import '../../auth/domain/auth_repository.dart';
import '../data/workout_providers.dart';
import '../domain/workout_models.dart';
import '../domain/workout_rules.dart';
import 'widgets/exercise_how_to.dart';
import 'widgets/workout_cards.dart';

/// One routine's exercises (sets × target). The routine up next can be
/// started; drag handles change the order for this session only.
class RoutinePreviewScreen extends ConsumerStatefulWidget {
  const RoutinePreviewScreen({
    super.key,
    required this.dayNumber,
    this.workoutDay,
    this.viewOnly = false,
  });
  final int dayNumber;

  /// Shown as "Day 3" when opened from My Program.
  final int? workoutDay;

  /// Look only, no Start: a day that is not up yet or already done
  /// (Allen, 2026-12-19).
  final bool viewOnly;

  @override
  ConsumerState<RoutinePreviewScreen> createState() =>
      _RoutinePreviewScreenState();
}

class _RoutinePreviewScreenState extends ConsumerState<RoutinePreviewScreen> {
  List<int>? _order;

  /// The exercises [_order] belongs to: a routine that an admin changed
  /// starts in its own order again.
  String _orderOf = '';
  bool _busy = false;
  String? _error;

  Future<void> _start(Routine routine) async {
    final controller = ref.read(workoutControllerProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final started = await controller.start(routine, List.of(_order!));
      if (!mounted) return;
      if (!started) {
        setState(
          () => _error =
              'Your workout was just updated. Check it, then tap Start again.',
        );
        return;
      }
      context.pushReplacement(AppRoutes.workoutSession);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(workoutControllerProvider);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        Routine? routine;
        for (final r in controller.program?.routines ?? const <Routine>[]) {
          if (r.dayNumber == widget.dayNumber) routine = r;
        }
        if (routine == null) {
          return Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BackPill(onPressed: () => context.pop()),
                    const SizedBox(height: 24),
                    const Text('This routine is not part of your program.'),
                  ],
                ),
              ),
            ),
          );
        }
        final r = routine;
        final ids = r.lines.map((l) => l.id).join(',');
        if (_order == null || _orderOf != ids) {
          _order = [for (var i = 0; i < r.lines.length; i++) i];
          _orderOf = ids;
        }
        final order = _order!;
        final plan = controller.plan;
        // Only today's routine in the program can be started.
        final isNext =
            !widget.viewOnly && plan.todayRoutine?.dayNumber == r.dayNumber;
        final inSession =
            !widget.viewOnly &&
            plan.state == PlanState.inProgress &&
            controller.session?.routine.dayNumber == r.dayNumber;
        final canStart = isNext && plan.state == PlanState.ready;
        final next = nextText(plan, controller.today);
        final String? why = widget.viewOnly
            ? "You can look at this day. Only today's Up Next day can be "
                  "started."
            : switch (plan.state) {
                PlanState.inProgress =>
                  inSession
                      ? 'You have a workout in progress.'
                      : 'Finish or end the workout in progress first.',
                PlanState.doneToday =>
                  'Workout done today ✓  ${next ?? 'Come back tomorrow.'}',
                PlanState.restDay =>
                  'Today is a rest day in your program.'
                      '${next == null ? '' : '  $next.'}',
                PlanState.ready when !isNext =>
                  "Today's routine is ${plan.todayRoutine?.name}.",
                _ => null,
              };

        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                        sliver: SliverList.list(
                          children: [
                            Row(
                              children: [
                                BackPill(onPressed: () => context.pop()),
                                const Spacer(),
                                if (isNext) const InfoChip('Today'),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              programLabel(r.level, r.equipment),
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12.5,
                              ),
                            ),
                            GradientText(
                              widget.workoutDay != null
                                  ? 'Day ${widget.workoutDay}'
                                  : routineOf(
                                      r,
                                      controller.program!.routines.length,
                                    ),
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (r.title != null)
                              Text(
                                r.title!,
                                style: const TextStyle(fontSize: 14),
                              ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              children: [
                                InfoChip('${r.lines.length} exercises'),
                                InfoChip('${r.totalSets} sets'),
                                InfoChip('${r.restSeconds} s rest'),
                              ],
                            ),
                            const SizedBox(height: 14),
                            if (canStart)
                              const Text(
                                'Drag ≡ to change the order for today only.',
                                style: TextStyle(
                                  color: AppColors.textFaint,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        sliver: SliverReorderableList(
                          itemCount: order.length,
                          onReorderItem: (from, to) => setState(() {
                            order.insert(to, order.removeAt(from));
                          }),
                          itemBuilder: (context, i) {
                            final line = r.lines[order[i]];
                            return Material(
                              key: ValueKey(line.id),
                              color: AppColors.background,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    if (canStart)
                                      ReorderableDragStartListener(
                                        index: i,
                                        child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Icon(
                                            Icons.drag_handle,
                                            key: Key('drag-${line.id}'),
                                            color: AppColors.textMuted,
                                            semanticLabel: 'Drag to reorder',
                                          ),
                                        ),
                                      )
                                    else
                                      const SizedBox(width: 12),
                                    Container(
                                      width: 34,
                                      height: 34,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: AppColors.buttonFill,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${i + 1}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            line.name,
                                            key: Key('preview-line-$i'),
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          Text(
                                            '${line.planLabel} • '
                                            '${line.muscleGroup}'
                                            '${line.dumbbellCount == null ? '' : ' • ${dumbbellCountText(line.dumbbellCount!)}'}',
                                            style: const TextStyle(
                                              color: AppColors.textMuted,
                                              fontSize: 12.5,
                                            ),
                                          ),
                                          if (line.changedNote != null)
                                            Text(
                                              line.changedNote!,
                                              key: Key('changed-$i'),
                                              style: const TextStyle(
                                                color: AppColors.accent,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    HowToButton(
                                      line: line,
                                      controller: controller,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      if (r.leftOut.isNotEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(24, 10, 20, 8),
                          sliver: SliverList.list(
                            children: [
                              for (final x in r.leftOut)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    x.note,
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.error),
                          ),
                        ),
                      if (why != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            why,
                            key: const Key('preview-why'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      if (widget.viewOnly)
                        const SizedBox.shrink()
                      else if (inSession)
                        GradientButton(
                          label: 'Continue workout',
                          onPressed: () =>
                              context.pushReplacement(AppRoutes.workoutSession),
                        )
                      else
                        GradientButton(
                          key: const Key('preview-start'),
                          label: 'Start Workout',
                          busy: _busy,
                          onPressed: canStart ? () => _start(r) : null,
                        ),
                    ],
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
