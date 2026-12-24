import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/gradient_button.dart';
import '../../../../core/widgets/secondary_button.dart';
import '../../../../core/widgets/popup.dart';
import '../../../auth/domain/auth_repository.dart';
import '../../domain/exercise_info.dart';
import '../../domain/exercise_library.dart';
import '../../domain/workout_controller.dart';
import '../../domain/workout_models.dart';

/// An exercise's picture or GIF, loaded from the internet. Its box keeps the
/// same size while loading or without internet, so nothing jumps.
class ExercisePicture extends StatefulWidget {
  /// A new exercise gets a new box, never the old exercise's picture.
  ExercisePicture(this.path, {required this.controller, required this.size})
    : super(key: ValueKey('picture-$path'));

  final String path;
  final WorkoutController controller;
  final double size;

  @override
  State<ExercisePicture> createState() => _ExercisePictureState();
}

class _ExercisePictureState extends State<ExercisePicture> {
  Uint8List? _bytes;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await widget.controller.picture(widget.path);
      if (mounted) setState(() => _bytes = bytes);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(
        () => _problem = e.message == AuthMessages.noInternet
            ? 'Picture needs internet'
            : 'Picture could not be loaded',
      );
    }
  }

  void _again() {
    setState(() => _problem = null);
    _load();
  }

  Widget _note(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Text(
        text,
        key: const Key('picture-note'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.glowTextMuted, fontSize: 12.5),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final problem = _problem;
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: widget.size,
          height: widget.size,
          color: AppColors.buttonFill,
          child: bytes != null
              ? Image.memory(
                  bytes,
                  key: const Key('exercise-picture'),
                  semanticLabel: 'How the exercise looks',
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  // An admin's own picture can be very large.
                  cacheWidth: 720,
                  errorBuilder: (_, _, _) =>
                      _note('Picture could not be loaded'),
                )
              : problem != null
              ? InkWell(
                  key: const Key('picture-again'),
                  onTap: _again,
                  child: _note('$problem.\nTap to try again.'),
                )
              : const Center(
                  child: SizedBox.square(
                    dimension: 26,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                ),
        ),
      ),
    );
  }
}

/// The ? beside an exercise's name; nothing when there is no picture and no
/// steps. [onOpen] and [onClosed] let a workout stop its timers.
class HowToButton extends StatelessWidget {
  const HowToButton({
    super.key,
    required this.line,
    required this.controller,
    this.onOpen,
    this.onClosed,
  });

  final RoutineLine line;
  final WorkoutController controller;
  final VoidCallback? onOpen;
  final VoidCallback? onClosed;

  @override
  Widget build(BuildContext context) {
    final info = controller.infoOf(line.exerciseId);
    if (info == null || !info.hasHowTo) return const SizedBox.shrink();
    return IconButton(
      key: Key('how-to-${line.id}'),
      tooltip: 'How to do it',
      icon: const Icon(Icons.help, color: AppColors.text, size: 22),
      onPressed: () async {
        onOpen?.call();
        await showHowTo(context, line, info, controller);
        onClosed?.call();
      },
    );
  }
}

/// The instructions of an exercise in a routine.
Future<void> showHowTo(
  BuildContext context,
  RoutineLine line,
  ExerciseInfo info,
  WorkoutController controller,
) => showExerciseCard(
  context,
  (_) => ExerciseCard(
    name: line.name,
    detailLabel: 'TARGET',
    detail: line.targetLabel,
    muscle: line.muscleGroup,
    info: info,
    controller: controller,
  ),
);

/// Slides an [ExerciseCard] up from the bottom.
Future<void> showExerciseCard(BuildContext context, WidgetBuilder card) =>
    Popup.sheet<void>(
      context: context,
      isScrollControlled: true,
      builder: card,
    );

/// Picture, steps and muscles of an exercise, for a workout and the library.
/// The only place in the app that shows the picture's credit (Allen,
/// 2026-12-22).
class ExerciseCard extends StatelessWidget {
  const ExerciseCard({
    super.key,
    required this.name,
    required this.detailLabel,
    required this.detail,
    required this.info,
    required this.controller,
    this.muscle,
    this.problem,
    this.onAgain,
  });

  final String name;

  /// "TARGET" and "12 reps", or "EQUIPMENT" and "Barbell".
  final String detailLabel;
  final String detail;

  /// Null while it is loading, or when [problem] says why not.
  final ExerciseInfo? info;
  final WorkoutController controller;

  /// Shown when the exercise has no main muscle of its own.
  final String? muscle;
  final String? problem;
  final VoidCallback? onAgain;

  static const _heading = TextStyle(
    color: AppColors.accent,
    fontSize: 14,
    fontWeight: FontWeight.w800,
  );

  @override
  Widget build(BuildContext context) {
    final info = this.info;
    final problem = this.problem;
    final picture = info?.picture;
    final credit = info?.credit;
    final muscles = [?(info?.mainMuscle ?? muscle), ...?info?.otherMuscles];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      maxChildSize: 0.88,
      minChildSize: 0.4,
      // Let go halfway: back up, or closed.
      snap: true,
      builder: (context, scroll) => SafeArea(
        top: false,
        child: Column(
          key: const Key('how-to-card'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.glowTrack,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                children: [
                  Text(
                    name,
                    key: const Key('how-to-name'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (picture != null) ...[
                    const SizedBox(height: 14),
                    ExercisePicture(picture, controller: controller, size: 240),
                    if (credit != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          credit,
                          key: const Key('how-to-credit'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.glowTextMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Text(detailLabel, style: _heading),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          detail,
                          key: const Key('how-to-target'),
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  if (problem != null) ...[
                    const SizedBox(height: 22),
                    Text(
                      problem,
                      key: const Key('how-to-problem'),
                      style: const TextStyle(color: AppColors.error),
                    ),
                    const SizedBox(height: 12),
                    SecondaryButton(
                      key: const Key('how-to-again'),
                      label: 'Try Again',
                      onPressed: onAgain,
                    ),
                  ] else if (info == null)
                    const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (!info.hasHowTo) ...[
                    const SizedBox(height: 22),
                    const Text(
                      'No picture or instructions yet.',
                      key: Key('how-to-none'),
                      style: TextStyle(color: AppColors.glowTextMuted),
                    ),
                  ],
                  if (info != null && info.steps.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const Text('INSTRUCTIONS', style: _heading),
                    for (final (i, step) in info.steps.indexed)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 26,
                              child: Text(
                                '${i + 1}.',
                                style: const TextStyle(
                                  color: AppColors.glowTextMuted,
                                  height: 1.4,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                step,
                                style: const TextStyle(height: 1.4),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  if (muscles.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const Text('FOCUS AREA', style: _heading),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (i, m) in muscles.indexed)
                          _Muscle(m, main: i == 0),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: GradientButton(
                key: const Key('how-to-close'),
                label: 'Close',
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "● Glutes": the main muscle has the bright dot.
class _Muscle extends StatelessWidget {
  const _Muscle(this.name, {this.main = false});
  final String name;
  final bool main;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: AppColors.pillFill,
      border: const Border.fromBorderSide(AppColors.pillLine),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.circle,
          size: 9,
          color: main ? AppColors.accent : AppColors.steelBlue,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            LibraryExercise.capital(name),
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    ),
  );
}
