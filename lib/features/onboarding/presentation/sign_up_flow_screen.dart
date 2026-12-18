import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/presentation/sign_up_screen.dart';
import '../data/onboarding_providers.dart';
import 'body_step.dart';
import 'conditions_step.dart';
import 'simple_steps.dart';
import 'step_host.dart';
import 'summary_step.dart';

/// Sign-up steps 1-7 on one screen address. Shows the step the user is on;
/// Back (the pill or the phone's back button) goes one step back.
class SignUpFlowScreen extends ConsumerWidget {
  const SignUpFlowScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flow = ref.watch(signUpFlowProvider);
    return ListenableBuilder(
      listenable: flow,
      builder: (context, _) {
        final step = flow.step;
        final host = SignUpStepHost(flow);
        // Each step keeps its own boxes; the key starts them fresh from
        // the saved answers when the step changes.
        final Widget page = switch (step) {
          1 => SignUpScreen(key: const ValueKey(1), flow: flow),
          2 => BodyStep(key: const ValueKey(2), flow: host),
          3 => ActivityStep(key: const ValueKey(3), flow: host),
          4 => FitnessStep(key: const ValueKey(4), flow: host),
          5 => ConditionsStep(key: const ValueKey(5), flow: host),
          6 => GoalStep(key: const ValueKey(6), flow: host),
          _ => SummaryStep(key: const ValueKey(7), flow: flow),
        };
        return PopScope(
          // Step 1 handles leaving itself (it may ask first).
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (step > 1) flow.back();
          },
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: page,
          ),
        );
      },
    );
  }
}
