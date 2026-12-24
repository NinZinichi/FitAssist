import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../auth/domain/auth_repository.dart';
import '../../auth/presentation/widgets/auth_page.dart';
import '../data/onboarding_providers.dart';

/// Right after the sign-up code: saves the answers to the new account.
/// When saved, the screen map goes to Home by itself.
class SavingScreen extends ConsumerStatefulWidget {
  const SavingScreen({super.key});

  @override
  ConsumerState<SavingScreen> createState() => _SavingScreenState();
}

class _SavingScreenState extends ConsumerState<SavingScreen> {
  String? _error;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _save();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(signUpFlowProvider).saveToAccount();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: GlowScaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: _error == null
                  ? const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 18),
                        Text(
                          'Saving your answers…',
                          style: TextStyle(color: AppColors.glowTextMuted),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Your email is confirmed, but your answers '
                          'were not saved yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        FormMessage(_error!),
                        const SizedBox(height: 18),
                        GradientButton(
                          label: 'Try again',
                          busy: _busy,
                          onPressed: _save,
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
