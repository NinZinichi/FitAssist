import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'glow_background.dart';

/// Second-choice button: a dark pill with white text, no outline
/// (mockup "Log In" button on the Welcome screen).
/// [danger]: a red pill instead, e.g. Log Out.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    const shape = StadiumBorder();
    return DecoratedBox(
      decoration: ShapeDecoration(
        gradient: GlowBackground.cardGradientOf(context),
        shape: shape,
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: 54,
            width: double.infinity,
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: danger ? AppColors.error : AppColors.text,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
