import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// "← Back" pill from the mockup's top-left corner.
class BackPill extends StatelessWidget {
  const BackPill({super.key, required this.onPressed});

  final VoidCallback onPressed;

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
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              '←  Back',
              style: TextStyle(
                color: AppColors.accent,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
