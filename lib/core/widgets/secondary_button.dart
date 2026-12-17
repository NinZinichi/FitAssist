import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Second-choice button: a dark pill with a thin line and white text
/// (mockup "Log In" button on the Welcome screen).
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    const shape = StadiumBorder(side: BorderSide(color: AppColors.border));
    return DecoratedBox(
      decoration: const ShapeDecoration(
        gradient: AppColors.cardGradient,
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
                style: const TextStyle(
                  color: AppColors.text,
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
