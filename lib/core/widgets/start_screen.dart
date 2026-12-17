import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../supabase/supabase_setup.dart';
import '../theme/app_colors.dart';
import 'gradient_text.dart';

/// Server check, run once when the start screen opens.
final serverCheckProvider = FutureProvider<ServerCheck>(
  (ref) => checkServer(ref.watch(supabaseClientProvider)),
);

/// Temporary Android start screen (step 2.1).
/// Step 2.2 replaces it with sign up / sign in.
class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const GradientText(
                  'FitAssist',
                  style: TextStyle(
                    fontSize: 46,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Sign in comes in step 2.2',
                  style: TextStyle(color: AppColors.textMuted),
                ),
                // Only in test builds, never in the real app.
                if (kDebugMode) ...[
                  const SizedBox(height: 32),
                  const _ServerCheckCard(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ServerCheckCard extends ConsumerWidget {
  const _ServerCheckCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final check = ref.watch(serverCheckProvider);
    final (String text, Color color) = switch (check) {
      AsyncData(value: ServerCheck.connectedAndProtected) => (
        'Server: connected, data protected',
        AppColors.success,
      ),
      AsyncData(value: ServerCheck.dataNotProtected) => (
        'Server: connected, but data is NOT protected',
        AppColors.error,
      ),
      AsyncData(value: ServerCheck.badKey) => (
        'Server: key refused (check env/dev.json)',
        AppColors.error,
      ),
      AsyncData(value: ServerCheck.unreachable) || AsyncError() => (
        'Server: cannot reach (internet or address)',
        AppColors.error,
      ),
      _ => ('Server: checking...', AppColors.textMuted),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Text(
          text,
          key: const Key('server-check'),
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
