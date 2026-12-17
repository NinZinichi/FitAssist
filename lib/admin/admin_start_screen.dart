import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';

/// Temporary Web Admin screen (step 2.1). The real Web Admin is Step 3.
class AdminStartScreen extends StatelessWidget {
  const AdminStartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'FitAssist Admin',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                color: AppColors.accent,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Coming in Step 3',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
