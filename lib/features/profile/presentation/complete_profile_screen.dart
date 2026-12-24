import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/glow_scaffold.dart';

import '../../onboarding/domain/sign_up_draft.dart';
import '../../onboarding/presentation/body_step.dart';
import '../../onboarding/presentation/conditions_step.dart';
import '../../onboarding/presentation/simple_steps.dart';
import '../../onboarding/presentation/step_host.dart';
import '../data/profile_providers.dart';
import '../domain/profile_controller.dart';
import '../domain/user_profile.dart';

/// For an account with no sign-up answers (e.g. the email code was typed
/// on another phone; SPEC section 2): the same 5 question steps as sign-up,
/// then every answer is saved at once (save_onboarding).
class CompleteProfileHost extends ChangeNotifier implements StepHost {
  CompleteProfileHost({required this.controller, required UserProfile profile})
    : draft = profile.toDraft();

  final ProfileController controller;

  @override
  final SignUpDraft draft;

  @override
  int step = 2;

  static const lastQuestion = 6;

  @override
  void edit(void Function(SignUpDraft d) change) {
    change(draft);
    notifyListeners();
  }

  @override
  bool get showsProgress => false;

  @override
  String get mainLabel => step == lastQuestion ? 'Save My Profile' : 'Next';

  @override
  void goBack(BuildContext context) {
    if (step > 2) {
      step--;
      notifyListeners();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Future<bool> confirmMain(BuildContext context) async => true;

  @override
  Future<void> mainAction(BuildContext context) async {
    if (step < lastQuestion) {
      step++;
      notifyListeners();
      return;
    }
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await controller.save((repo) => repo.saveAllAnswers(draft));
    messenger.showSnackBar(
      const SnackBar(content: Text('Your fitness profile is saved.')),
    );
    navigator.pop();
  }
}

class CompleteProfileScreen extends ConsumerStatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  ConsumerState<CompleteProfileScreen> createState() =>
      _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends ConsumerState<CompleteProfileScreen> {
  CompleteProfileHost? _host;

  @override
  void initState() {
    super.initState();
    final controller = ref.read(profileControllerProvider);
    final profile = controller.profile;
    if (profile != null) {
      _host = CompleteProfileHost(controller: controller, profile: profile);
    }
  }

  @override
  void dispose() {
    _host?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final host = _host;
    if (host == null) {
      return const GlowScaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) => PopScope(
        canPop: host.step == 2,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) host.goBack(context);
        },
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: switch (host.step) {
            2 => BodyStep(key: const ValueKey(2), flow: host),
            3 => ActivityStep(key: const ValueKey(3), flow: host),
            4 => FitnessStep(key: const ValueKey(4), flow: host),
            5 => ConditionsStep(key: const ValueKey(5), flow: host),
            _ => GoalStep(key: const ValueKey(6), flow: host),
          },
        ),
      ),
    );
  }
}
