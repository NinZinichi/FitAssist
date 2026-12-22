import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/gradient_text.dart';
import '../../../core/widgets/secondary_button.dart';
import 'widgets/welcome_gallery.dart';

/// Mockup 01: Welcome, with the picture gallery (tweak 7).
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Taller phones: the name sits lower, closer to the pictures (Allen).
    final extra = ((MediaQuery.sizeOf(context).height - 640) * 0.2).clamp(
      0.0,
      56.0,
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(height: 32 + extra),
            const GradientText(
              'FitAssist',
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 20),
            // Full width: the pictures at the sides touch the screen edges.
            const Expanded(child: WelcomeGallery()),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                children: [
                  GradientButton(
                    label: 'Sign Up with Email',
                    onPressed: () => context.push(AppRoutes.signUp),
                  ),
                  const SizedBox(height: 12),
                  SecondaryButton(
                    label: 'Log In',
                    onPressed: () => context.push(AppRoutes.logIn),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => context.push(AppRoutes.forgotPassword),
                    child: const Text(
                      'Forgot your password?',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
