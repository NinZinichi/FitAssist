import 'package:material_ui/material_ui.dart';

import '../../../core/utils/ph_date.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/step_progress.dart';
import '../../auth/presentation/widgets/auth_page.dart';
import '../domain/sign_up_draft.dart';
import '../domain/sign_up_flow.dart';
import 'widgets/choice_widgets.dart';

/// Frame of onboarding steps 2-6 (mockup 03-06): Back, "Step X of 7",
/// step bars, title, the questions, then Next. Next stays off until the
/// step is answered; the line above it says what is missing.
class OnboardingFrame extends StatelessWidget {
  const OnboardingFrame({
    super.key,
    required this.flow,
    required this.title,
    required this.children,
    this.subtitle,
  });

  final SignUpFlow flow;
  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final step = flow.step;
    final missing = flow.draft.problemOn(step, PhDate.today());
    return AuthPage(
      title: title,
      subtitle: subtitle,
      onBack: flow.back,
      stepLabel: 'Step $step of ${SignUpDraft.lastStep}',
      belowTitle: StepProgress(step: step),
      children: [
        ...children,
        const SizedBox(height: 24),
        MissingHint(missing),
        GradientButton(
          key: const Key('next'),
          label: 'Next',
          onPressed: missing == null
              ? () {
                  FocusScope.of(context).unfocus();
                  flow.next();
                }
              : null,
        ),
      ],
    );
  }
}
