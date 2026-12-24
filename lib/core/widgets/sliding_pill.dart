import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// The white pill behind the chosen item of a row of [count] equally wide
/// items. It slides to the new item (Allen, 2026-12-24; it used to jump).
/// Used by the bottom tab bar and the Day / Week / Month switches; put it
/// under the items in a Stack.
class SlidingPill extends StatelessWidget {
  const SlidingPill({
    super.key,
    required this.index,
    required this.count,
    this.width,
    this.height,
    this.shadows,
  });

  final int index;
  final int count;

  /// Null: as wide / as tall as the item's place.
  final double? width;
  final double? height;

  /// A glow around the pill, for the raised tab of the bottom bar.
  final List<BoxShadow>? shadows;

  static const curve = Curves.easeInOutCubic;

  /// How long a slide takes; none when the phone's animations are off.
  static Duration durationOf(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 350);

  @override
  Widget build(BuildContext context) => AnimatedAlign(
    duration: durationOf(context),
    curve: curve,
    alignment: Alignment(count < 2 ? 0 : -1 + 2 * index / (count - 1), 0),
    child: FractionallySizedBox(
      widthFactor: 1 / count,
      heightFactor: 1,
      child: Center(
        child: SizedBox(
          width: width ?? double.infinity,
          height: height ?? double.infinity,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: AppColors.text,
              shape: const StadiumBorder(),
              shadows: shadows,
            ),
          ),
        ),
      ),
    ),
  );
}
