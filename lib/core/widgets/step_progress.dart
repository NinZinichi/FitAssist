import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// "Step X of 7" bars from the mockup: white for done steps, dark for the rest.
/// Step 1 is Create Account; steps 2-7 are onboarding (2.4).
class StepProgress extends StatelessWidget {
  const StepProgress({super.key, required this.step, this.total = 7});

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 1; i <= total; i++) ...[
          if (i > 1) const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: i <= step ? AppColors.text : AppColors.glowTrack,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
