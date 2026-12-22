import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/gradient_button.dart';
import '../../../auth/domain/auth_repository.dart';
import '../../domain/exercise_info.dart';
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
        style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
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
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: AppColors.background,
          shape: const RoundedRectangleBorder(
            side: BorderSide(color: AppColors.border),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (_) =>
              _HowToCard(line: line, info: info, controller: controller),
        );
        onClosed?.call();
      },
    );
  }
}

class _HowToCard extends StatelessWidget {
  const _HowToCard({
    required this.line,
    required this.info,
    required this.controller,
  });

  final RoutineLine line;
  final ExerciseInfo info;
  final WorkoutController controller;

  static const _heading = TextStyle(
    color: AppColors.accent,
    fontSize: 14,
    fontWeight: FontWeight.w800,
  );

  @override
  Widget build(BuildContext context) {
    final picture = info.picture;
    final credit = info.credit;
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
                  color: AppColors.track,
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
                    line.name,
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
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      const Text('TARGET', style: _heading),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          line.targetLabel,
                          key: const Key('how-to-target'),
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  if (info.steps.isNotEmpty) ...[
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
                                  color: AppColors.textMuted,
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
                  const SizedBox(height: 22),
                  const Text('FOCUS AREA', style: _heading),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _Muscle(info.mainMuscle ?? line.muscleGroup, main: true),
                      for (final m in info.otherMuscles) _Muscle(m),
                    ],
                  ),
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
      color: AppColors.buttonFill,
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
            name.isEmpty ? name : name[0].toUpperCase() + name.substring(1),
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    ),
  );
}
