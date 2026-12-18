import 'package:material_ui/material_ui.dart';

import '../domain/sign_up_draft.dart';
import '../domain/sign_up_flow.dart';

/// What a question step (2-6) needs from the screen around it: the answers,
/// a way to change them, and what Back and the main button do.
/// Sign-up uses [SignUpStepHost] (Next goes to the next step); Profile &
/// Settings uses its own (the button saves the changes). This way the same
/// question screens, with the same rules, are used in both places.
abstract class StepHost implements Listenable {
  SignUpDraft get draft;
  void edit(void Function(SignUpDraft d) change);

  /// Which step's questions are shown (2-6); its rules decide when the main
  /// button works.
  int get step;

  /// True during sign-up: shows "Step X of 7" and the step bars.
  bool get showsProgress;

  /// "Next" or "Save Changes".
  String get mainLabel;

  void goBack(BuildContext context);

  /// Asked before the main button's work starts (e.g. "Change fitness
  /// level?"). False = do nothing.
  Future<bool> confirmMain(BuildContext context);

  /// The main button. Throws an AuthFailure (plain words) when it fails.
  Future<void> mainAction(BuildContext context);
}

/// Sign-up: Back goes one step back, Next one step forward.
class SignUpStepHost implements StepHost {
  SignUpStepHost(this.flow);
  final SignUpFlow flow;

  @override
  SignUpDraft get draft => flow.draft;

  @override
  void edit(void Function(SignUpDraft d) change) => flow.edit(change);

  @override
  int get step => flow.step;

  @override
  bool get showsProgress => true;

  @override
  String get mainLabel => 'Next';

  @override
  void goBack(BuildContext context) => flow.back();

  @override
  Future<bool> confirmMain(BuildContext context) async => true;

  @override
  Future<void> mainAction(BuildContext context) async => flow.next();

  @override
  void addListener(VoidCallback listener) => flow.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => flow.removeListener(listener);
}
