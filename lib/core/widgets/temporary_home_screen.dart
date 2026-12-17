import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/data/auth_providers.dart';
import '../router/app_routes.dart';
import '../theme/app_colors.dart';
import 'gradient_button.dart';
import 'gradient_text.dart';
import 'secondary_button.dart';

/// Temporary screen after signing in (step 2.2).
/// Onboarding (2.4) and the real Home (2.5) replace it.
class TemporaryHomeScreen extends ConsumerWidget {
  const TemporaryHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authRepositoryProvider);
    final pin = ref.watch(pinLockProvider);
    final name = auth.currentFirstName;

    return ListenableBuilder(
      listenable: pin,
      builder: (context, _) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
            child: Column(
              children: [
                if (!pin.hasPin) const _PinReminder(),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GradientText(
                        name == null || name.isEmpty
                            ? 'Welcome!'
                            : 'Hi, $name!',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Signed in as ${auth.currentEmail ?? ''}',
                        key: const Key('signed-in-as'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Onboarding and Home come in steps 2.4 and 2.5',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                SecondaryButton(
                  label: 'Log Out',
                  onPressed: () => ref.read(authRepositoryProvider).signOut(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown until the user sets a PIN (SPEC section 2: required, set later).
/// In 2.5 this button opens Profile & Settings -> Security & PIN.
class _PinReminder extends StatelessWidget {
  const _PinReminder();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('pin-reminder'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppColors.cardGradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_outline, color: AppColors.accent, size: 20),
              SizedBox(width: 8),
              Text(
                'Set up your PIN',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Protect your account with a 6-digit PIN. '
            'The app asks for it when you open it.',
            style: TextStyle(color: AppColors.textMuted, height: 1.4),
          ),
          const SizedBox(height: 12),
          GradientButton(
            label: 'Set Up PIN',
            onPressed: () => context.push(AppRoutes.pinCreate),
          ),
        ],
      ),
    );
  }
}
