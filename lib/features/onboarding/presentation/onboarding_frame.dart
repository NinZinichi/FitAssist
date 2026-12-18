import 'package:material_ui/material_ui.dart';

import '../../../core/utils/ph_date.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/step_progress.dart';
import '../../auth/domain/auth_repository.dart';
import '../../auth/presentation/widgets/auth_page.dart';
import '../domain/sign_up_draft.dart';
import 'step_host.dart';
import 'widgets/choice_widgets.dart';

/// Frame of onboarding steps 2-6 (mockup 03-06): Back, "Step X of 7",
/// step bars, title, the questions, then Next. Next stays off until the
/// step is answered; the line above it says what is missing.
/// In Profile & Settings the same frame has no step bars and the button
/// says "Save Changes".
class OnboardingFrame extends StatefulWidget {
  const OnboardingFrame({
    super.key,
    required this.flow,
    required this.title,
    required this.children,
    this.subtitle,
  });

  final StepHost flow;
  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  State<OnboardingFrame> createState() => _OnboardingFrameState();
}

class _OnboardingFrameState extends State<OnboardingFrame> {
  bool _busy = false;
  String? _error;

  Future<void> _main() async {
    FocusScope.of(context).unfocus();
    if (!await widget.flow.confirmMain(context) || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.flow.mainAction(context);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final flow = widget.flow;
    final step = flow.step;
    final missing = flow.draft.problemOn(step, PhDate.today());
    return AuthPage(
      title: widget.title,
      subtitle: widget.subtitle,
      onBack: () => flow.goBack(context),
      stepLabel: flow.showsProgress
          ? 'Step $step of ${SignUpDraft.lastStep}'
          : null,
      belowTitle: flow.showsProgress ? StepProgress(step: step) : null,
      children: [
        ...widget.children,
        const SizedBox(height: 24),
        MissingHint(missing),
        if (_error != null) ...[
          FormMessage(_error!),
          const SizedBox(height: 12),
        ],
        GradientButton(
          key: const Key('next'),
          label: flow.mainLabel,
          busy: _busy,
          onPressed: missing == null ? _main : null,
        ),
      ],
    );
  }
}
