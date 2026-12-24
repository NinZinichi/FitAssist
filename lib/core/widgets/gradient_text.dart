import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Big title text with the mockup's color fade (mint -> sky blue -> lavender).
/// Web Admin only: titles in the phone app are solid white (Allen, 2026-12-24).
class GradientText extends StatelessWidget {
  const GradientText(
    this.text, {
    super.key,
    this.style,
    this.gradient = AppColors.titleGradient,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final Gradient gradient;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => gradient.createShader(bounds),
      child: Text(
        text,
        textAlign: textAlign,
        // The fade replaces this color; white keeps it bright.
        style: (style ?? const TextStyle()).copyWith(color: AppColors.text),
      ),
    );
  }
}
