import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/data/auth_providers.dart';
import '../theme/app_colors.dart';
import 'gradient_text.dart';
import 'secondary_button.dart';

/// Temporary screen after signing in (step 2.2).
/// PIN (2.3), onboarding (2.4) and the real Home (2.5) replace it.
class TemporaryHomeScreen extends ConsumerWidget {
  const TemporaryHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authRepositoryProvider);
    final name = auth.currentFirstName;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
          child: Column(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GradientText(
                      name == null || name.isEmpty ? 'Welcome!' : 'Hi, $name!',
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
                      'PIN, onboarding and Home come in steps 2.3 to 2.5',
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
    );
  }
}
