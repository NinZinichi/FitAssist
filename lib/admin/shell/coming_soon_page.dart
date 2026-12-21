import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../admin_router.dart';
import 'admin_page_frame.dart';

/// A menu page that is not built yet.
class ComingSoonPage extends StatelessWidget {
  const ComingSoonPage({super.key, required this.page});

  final AdminPage page;

  @override
  Widget build(BuildContext context) {
    return AdminPageFrame(
      title: page.title,
      subtitle: page.subtitle,
      child: Align(
        alignment: Alignment.topLeft,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            gradient: AppColors.cardGradient,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(page.icon, color: AppColors.accent, size: 32),
              const SizedBox(height: 12),
              const Text(
                'Coming soon',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
