import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/dumbbell_plates.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../../core/widgets/popup.dart';
import '../../auth/domain/auth_repository.dart';
import '../../onboarding/domain/body_math.dart';
import '../../onboarding/presentation/widgets/choice_widgets.dart';
import '../data/workout_providers.dart';
import '../domain/workout_controller.dart';
import '../domain/workout_models.dart';
import '../domain/workout_rules.dart';
import '../domain/workout_session.dart';
import 'widgets/exercise_how_to.dart';
import 'widgets/workout_cards.dart';

/// The workout itself (SPEC section 4): one set per screen -> Next ->
/// rest timer (+10 s, Skip) -> ... -> Workout Complete. Reps are
/// pre-filled with the top of the range (1 at least: no skipping); holds
/// get a countdown that rings at 0. The screen stays on.
class WorkoutSessionScreen extends ConsumerStatefulWidget {
  const WorkoutSessionScreen({super.key});

  @override
  ConsumerState<WorkoutSessionScreen> createState() =>
      _WorkoutSessionScreenState();
}

class _WorkoutSessionScreenState extends ConsumerState<WorkoutSessionScreen> {
  late final WorkoutController _controller;
  Timer? _ticker;
  WorkoutLog? _finished;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(workoutControllerProvider);
    _awake(true);
    // Closed while the how-to card was open: the timers go on from there.
    if (_controller.session?.pausedAt != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resume());
    }
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final s = _controller.session;
      if (s == null) return;
      _controller.tick();
      // Redraw the countdowns.
      if (s.phase == SessionPhase.rest || s.holdRunning) setState(() {});
    });
  }

  Future<void> _awake(bool on) async {
    try {
      await _controller.device.keepAwake(on);
    } catch (_) {}
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _awake(false);
    super.dispose();
  }

  void _pause() => _controller.update((s) => s.pause(_controller.now()));
  void _resume() => _controller.update((s) => s.resume(_controller.now()));

  HowToButton _howTo(RoutineLine line) => HowToButton(
    line: line,
    controller: _controller,
    onOpen: _pause,
    onClosed: _resume,
  );

  Future<void> _next() async {
    final s = _controller.session;
    if (s == null) return;
    var last = false;
    await _controller.update((s) => last = s.next(_controller.now()));
    if (last) await _save();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final log = await _controller.finish();
      if (mounted) setState(() => _finished = log);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _saveError = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _askEnd() async {
    final end = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Popup.color,
        shape: Popup.shape(24),
        title: const Text('End workout?'),
        content: const Text(
          'Nothing will be saved. Only finished workouts count.',
        ),
        actions: [
          TextButton(
            key: const Key('keep-going'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep Going'),
          ),
          TextButton(
            key: const Key('confirm-end'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'End Workout',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (end != true || !mounted) return;
    await _controller.quit();
    if (!mounted) return;
    _leave();
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final finished = _finished;
    if (finished != null) return _CompleteView(log: finished, onDone: _leave);

    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final s = _controller.session;
        if (s == null && _saving) {
          // Saved; the Complete screen comes next.
          return const GlowScaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (s == null) {
          return GlowScaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'No workout in progress.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    SecondaryButton(label: 'Back', onPressed: _leave),
                  ],
                ),
              ),
            ),
          );
        }
        final now = _controller.now();
        final Widget body;
        if (s.completedAt != null) {
          body = _SavingView(
            saving: _saving,
            error: _saveError,
            onRetry: _save,
            onEnd: _askEnd,
          );
        } else if (s.phase == SessionPhase.rest) {
          body = _RestView(
            session: s,
            now: now,
            controller: _controller,
            howTo: _howTo(s.step.line),
          );
        } else {
          body = _SetView(
            session: s,
            now: now,
            controller: _controller,
            onNext: _next,
            howTo: _howTo(s.step.line),
          );
        }
        final doneCount = s.done.length;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && s.completedAt == null) _askEnd();
          },
          child: GlowScaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          key: const Key('end-workout'),
                          onPressed: s.completedAt == null ? _askEnd : null,
                          icon: const Icon(Icons.close, semanticLabel: 'End'),
                        ),
                        Expanded(
                          child: Text(
                            '${s.routine.name} • '
                            'Exercise ${s.step.order} of ${s.exerciseCount}',
                            key: const Key('session-progress'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.glowTextMuted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: doneCount / s.steps.length,
                        minHeight: 6,
                        backgroundColor: AppColors.glowTrack,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Expanded(child: body),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Big round countdown.
class _Countdown extends StatelessWidget {
  const _Countdown({required this.seconds, required this.total, this.caption});

  final int seconds;
  final int total;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      height: 190,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: total <= 0 ? 0 : (seconds / total).clamp(0.0, 1.0),
            strokeWidth: 10,
            strokeCap: StrokeCap.round,
            backgroundColor: AppColors.glowTrack,
            color: AppColors.accent,
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$seconds',
                  key: const Key('countdown'),
                  style: const TextStyle(
                    fontSize: 54,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (caption != null)
                  Text(
                    caption!,
                    style: const TextStyle(color: AppColors.glowTextMuted),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RestView extends StatelessWidget {
  const _RestView({
    required this.session,
    required this.now,
    required this.controller,
    required this.howTo,
  });

  final WorkoutSession session;
  final DateTime now;
  final WorkoutController controller;
  final Widget howTo;

  @override
  Widget build(BuildContext context) {
    final up = session.step;
    final left = session.restRemaining(now);
    return Column(
      key: const Key('rest-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Rest',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 24),
        Center(
          child: _Countdown(
            seconds: left,
            total: left > session.routine.restSeconds
                ? left
                : session.routine.restSeconds,
            caption: 'seconds',
          ),
        ),
        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(
              child: SecondaryButton(
                key: const Key('rest-plus'),
                label: '+10 s',
                onPressed: () => controller.update((s) => s.addRest()),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SecondaryButton(
                key: const Key('rest-skip'),
                label: 'Skip',
                onPressed: () => controller.update((s) => s.skipRest()),
              ),
            ),
          ],
        ),
        const Spacer(),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Up next',
                style: TextStyle(color: AppColors.glowTextMuted, fontSize: 12),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      up.line.name,
                      key: const Key('up-next'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  howTo,
                ],
              ),
              Text(
                'Set ${up.setNumber} of ${up.line.sets} • '
                '${up.line.targetLabel}',
                style: const TextStyle(color: AppColors.glowTextMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SetView extends StatelessWidget {
  const _SetView({
    required this.session,
    required this.now,
    required this.controller,
    required this.onNext,
    required this.howTo,
  });

  final WorkoutSession session;
  final DateTime now;
  final WorkoutController controller;
  final VoidCallback onNext;
  final Widget howTo;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final step = s.step;
    final line = step.line;
    final kg = s.kgFor(step);
    final picture = controller.infoOf(line.exerciseId)?.picture;
    return Column(
      key: const Key('set-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Set ${step.setNumber} of ${line.sets}  •  '
                  '${line.muscleGroup}',
                  key: const Key('set-label'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (picture != null) ...[
                  const SizedBox(height: 14),
                  // Smaller on a short phone, so the reps stay in view.
                  ExercisePicture(
                    picture,
                    controller: controller,
                    size: (MediaQuery.sizeOf(context).height * 0.22).clamp(
                      120,
                      200,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        line.name,
                        key: const Key('exercise-name'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                    ),
                    howTo,
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Target: ${line.targetLabel}',
                  key: const Key('target'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.glowTextMuted),
                ),
                if (line.changedNote != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      line.changedNote!,
                      key: const Key('changed-note'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                const SizedBox(height: 26),
                if (line.isHold)
                  _HoldControls(session: s, now: now, controller: controller)
                else
                  _RepsControls(session: s, controller: controller),
                if (kg != null) ...[
                  const SizedBox(height: 26),
                  // "2 dumbbells · 5 kg" (per dumbbell; Allen, 2026-12-19).
                  Text(
                    dumbbellText(line.dumbbellCount, kg),
                    key: const Key('dumbbell-line'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (s.adjustable) ...[
                    // Adjustable dumbbells: the plates on each end
                    // (Allen, 2026-12-19; only plates count).
                    Text(
                      'Each end: ${DumbbellPlates.endText(s.platesFor(s.step) ?? const [])}',
                      key: const Key('plates-line'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.glowTextMuted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Tap − or + to change the weight any time.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.glowTextFaint,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _PlateStepper(session: s, controller: controller, kg: kg),
                  ] else ...[
                    const Text(
                      'Tap a weight to change it any time.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.glowTextFaint,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final w in s.optionsFor(line))
                          SizedBox(
                            width: 84,
                            child: PillChoice(
                              key: Key('kg-${BodyMath.trim1(w)}'),
                              label: '${BodyMath.trim1(w)} kg',
                              height: 42,
                              selected: w == kg,
                              onTap: () => controller.update((s) => s.setKg(w)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        if (!s.isFirstStep)
          TextButton(
            key: const Key('previous-set'),
            onPressed: () => controller.update((s) => s.previous()),
            child: const Text(
              '‹ Previous set',
              style: TextStyle(color: AppColors.glowTextMuted),
            ),
          ),
        const SizedBox(height: 6),
        GradientButton(
          key: const Key('next-set'),
          label: s.isLastStep ? 'Finish Workout' : 'Next',
          onPressed: s.canGoNext ? onNext : null,
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.label,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String label;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.35 : 1,
    child: Material(
      color: AppColors.pillFill,
      shape: const CircleBorder(side: AppColors.pillLine),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 60,
          height: 60,
          child: Icon(icon, size: 28, semanticLabel: label),
        ),
      ),
    ),
  );
}

class _RepsControls extends StatelessWidget {
  const _RepsControls({required this.session, required this.controller});
  final WorkoutSession session;
  final WorkoutController controller;

  @override
  Widget build(BuildContext context) {
    final step = session.step;
    final reps = session.repsFor(step);
    final side = step.line.perSide;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _RoundButton(
              key: const Key('reps-minus'),
              icon: Icons.remove,
              label: 'One less',
              onTap: reps > 1
                  ? () => controller.update((s) => s.setReps(reps - 1))
                  : null,
            ),
            SizedBox(
              width: 130,
              child: Text(
                '$reps',
                key: const Key('reps-value'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 64,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            _RoundButton(
              key: const Key('reps-plus'),
              icon: Icons.add,
              label: 'One more',
              onTap: reps < WorkoutRules.maxReps
                  ? () => controller.update((s) => s.setReps(reps + 1))
                  : null,
            ),
          ],
        ),
        Text(
          side == null ? 'reps' : 'reps each $side',
          style: const TextStyle(color: AppColors.glowTextMuted),
        ),
      ],
    );
  }
}

class _HoldControls extends StatelessWidget {
  const _HoldControls({
    required this.session,
    required this.now,
    required this.controller,
  });

  final WorkoutSession session;
  final DateTime now;
  final WorkoutController controller;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final step = s.step;
    final total = step.line.prefill;
    final held = s.heldFor(step);
    if (s.holdRunning) {
      return Column(
        children: [
          _Countdown(
            seconds: s.holdRemaining(now),
            total: s.holdSeconds ?? total,
            caption: 'hold',
          ),
          const SizedBox(height: 20),
          SecondaryButton(
            key: const Key('hold-stop'),
            label: 'Stop',
            onPressed: () =>
                controller.update((s) => s.stopHold(controller.now())),
          ),
        ],
      );
    }
    if (held != null) {
      return Column(
        children: [
          _Countdown(seconds: held, total: total, caption: 'seconds held'),
          const SizedBox(height: 12),
          Text(
            'Held $held s ✓',
            key: const Key('hold-done'),
            style: const TextStyle(
              color: AppColors.success,
              fontWeight: FontWeight.w800,
            ),
          ),
          TextButton(
            key: const Key('hold-again'),
            onPressed: () => controller.update((s) => s.clearHold()),
            child: const Text('Start over'),
          ),
        ],
      );
    }
    return Column(
      children: [
        _Countdown(seconds: total, total: total, caption: 'seconds'),
        const SizedBox(height: 20),
        SecondaryButton(
          key: const Key('hold-start'),
          label: 'Start',
          onPressed: () =>
              controller.update((s) => s.startHold(controller.now())),
        ),
      ],
    );
  }
}

class _SavingView extends StatelessWidget {
  const _SavingView({
    required this.saving,
    required this.error,
    required this.onRetry,
    required this.onEnd,
  });

  final bool saving;
  final String? error;
  final VoidCallback onRetry;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error == null) ...[
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 16),
          const Text('Saving your workout…', textAlign: TextAlign.center),
        ] else ...[
          Text(
            error!,
            key: const Key('save-error'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.error),
          ),
          const SizedBox(height: 18),
          GradientButton(
            key: const Key('save-retry'),
            label: 'Try Again',
            busy: saving,
            onPressed: onRetry,
          ),
          const SizedBox(height: 10),
          SecondaryButton(label: 'End Workout', danger: true, onPressed: onEnd),
        ],
      ],
    );
  }
}

/// "Workout Complete": the database's numbers (formula 7).
class _CompleteView extends StatelessWidget {
  const _CompleteView({required this.log, required this.onDone});
  final WorkoutLog log;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return GlowScaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
          child: Column(
            key: const Key('workout-complete'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              const Icon(
                Icons.check_circle,
                size: 72,
                color: AppColors.success,
              ),
              const SizedBox(height: 14),
              const Text(
                'Workout Complete!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                '${log.dayLabel}'
                '${log.routineTitle == null ? '' : ' • ${log.routineTitle}'}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.glowTextMuted),
              ),
              const SizedBox(height: 26),
              Text(
                kcalText(log.caloriesBurned),
                key: const Key('complete-kcal'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 56,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Text(
                'kcal burned',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.accent),
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  InfoChip(minutesText(log.duration), icon: Icons.schedule),
                  InfoChip('${BodyMath.trim1(log.weightKg)} kg'),
                  InfoChip('MET ${BodyMath.trim1(log.met)}'),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Calories = MET × body weight × hours (at most 3 hours).',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.glowTextFaint,
                  fontSize: 11.5,
                ),
              ),
              const Spacer(),
              GradientButton(
                key: const Key('complete-done'),
                label: 'Done',
                onPressed: onDone,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Adjustable dumbbells: − / + steps through every weight the plates can
/// make for this exercise (lightest first).
class _PlateStepper extends StatelessWidget {
  const _PlateStepper({
    required this.session,
    required this.controller,
    required this.kg,
  });
  final WorkoutSession session;
  final WorkoutController controller;
  final double kg;

  @override
  Widget build(BuildContext context) {
    final options = session.optionsFor(session.step.line);
    final i = options.indexOf(kg);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _RoundButton(
          key: const Key('kg-down'),
          icon: Icons.remove,
          label: 'Lighter',
          onTap: i > 0
              ? () => controller.update((s) => s.setKg(options[i - 1]))
              : null,
        ),
        SizedBox(
          width: 120,
          child: Text(
            '${DumbbellPlates.kg(kg)} kg',
            key: const Key('kg-value'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ),
        _RoundButton(
          key: const Key('kg-up'),
          icon: Icons.add,
          label: 'Heavier',
          onTap: i >= 0 && i < options.length - 1
              ? () => controller.update((s) => s.setKg(options[i + 1]))
              : null,
        ),
      ],
    );
  }
}
