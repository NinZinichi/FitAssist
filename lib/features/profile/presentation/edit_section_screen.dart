import 'dart:convert';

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
import 'profile_dialogs.dart';

/// The Profile & Settings sections that reuse the sign-up questions.
/// The numbers are the sign-up steps whose questions and rules they use.
abstract final class ProfileSections {
  static const body = 2;
  static const activity = 3;
  static const fitness = 4;
  static const conditions = 5;
  static const goal = 6;
}

/// Editing one section: the answers start from the saved profile;
/// "Save Changes" saves only this section. Leaving with unsaved changes
/// asks first.
class ProfileEditor extends ChangeNotifier implements StepHost {
  ProfileEditor({
    required this.step,
    required this.controller,
    required this.profile,
  }) : draft = profile.toDraft() {
    _original = _snapshot();
  }

  @override
  final int step;
  final ProfileController controller;
  final UserProfile profile;

  @override
  final SignUpDraft draft;
  late final String _original;

  /// True after a save, so leaving does not ask.
  bool saved = false;

  String _snapshot() {
    final j = draft.toJson()..remove('step');
    return jsonEncode(j);
  }

  /// Something differs from what is saved.
  bool get changed => !saved && _snapshot() != _original;

  @override
  void edit(void Function(SignUpDraft d) change) {
    change(draft);
    notifyListeners();
  }

  @override
  bool get showsProgress => false;

  @override
  String get mainLabel => 'Save Changes';

  @override
  void goBack(BuildContext context) => Navigator.of(context).maybePop();

  /// A new fitness level or days per week starts the program again at
  /// Day 1 (Allen, 2026-12-19), so it asks first.
  @override
  Future<bool> confirmMain(BuildContext context) async {
    if (!changed || step != ProfileSections.fitness) return true;
    final newLevel =
        profile.fitnessLevel != null &&
        draft.fitnessLevel != profile.fitnessLevel;
    final newDays =
        profile.daysPerWeek != null && draft.daysPerWeek != profile.daysPerWeek;
    if (newLevel || newDays) {
      return confirmDialog(
        context,
        title: newLevel ? 'Change fitness level?' : 'Change days per week?',
        message:
            'Your program starts again at Day 1 (Routine 1) on your next '
            'workout. Your past workouts stay saved.',
        confirmLabel: newLevel ? 'Change Level' : 'Change Days',
      );
    }
    return true;
  }

  @override
  Future<void> mainAction(BuildContext context) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!changed) {
      navigator.pop();
      return;
    }
    final d = draft;
    await controller.save((repo) {
      switch (step) {
        case ProfileSections.body:
          final w = d.weightKg;
          return repo.saveBody(
            sex: d.sex!,
            birthdate: d.birthdate!,
            heightCm: d.heightCm!,
            weightKg: w == profile.weightKg ? null : w,
          );
        case ProfileSections.activity:
          return repo.saveActivity(d.activityFactor!);
        case ProfileSections.fitness:
          return repo.saveFitness(
            level: d.fitnessLevel!,
            equipment: d.equipment!,
            dumbbells: d.dumbbells,
            dumbbellKind: d.dumbbellKind,
            plates: d.plates,
            daysPerWeek: d.daysPerWeek!,
          );
        case ProfileSections.conditions:
          return repo.saveConditions(d);
        default:
          return repo.saveGoal(d.goal!);
      }
    });
    saved = true;
    notifyListeners();
    messenger.showSnackBar(const SnackBar(content: Text('Changes saved.')));
    navigator.pop();
  }
}

/// Screen for one section ([step] is one of [ProfileSections]).
class EditSectionScreen extends ConsumerStatefulWidget {
  const EditSectionScreen({super.key, required this.step});
  final int step;

  @override
  ConsumerState<EditSectionScreen> createState() => _EditSectionScreenState();
}

class _EditSectionScreenState extends ConsumerState<EditSectionScreen> {
  ProfileEditor? _editor;

  @override
  void initState() {
    super.initState();
    final controller = ref.read(profileControllerProvider);
    final profile = controller.profile;
    if (profile != null) {
      _editor = ProfileEditor(
        step: widget.step,
        controller: controller,
        profile: profile,
      );
    }
  }

  @override
  void dispose() {
    _editor?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editor = _editor;
    if (editor == null) {
      // Opened before the profile loaded (should not happen): go back.
      return const GlowScaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return ListenableBuilder(
      listenable: editor,
      builder: (context, _) => PopScope(
        canPop: !editor.changed,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final navigator = Navigator.of(context);
          if (await confirmDiscard(context)) {
            editor.saved = true; // leave without asking again
            navigator.pop();
          }
        },
        child: switch (widget.step) {
          ProfileSections.body => BodyStep(flow: editor),
          ProfileSections.activity => ActivityStep(flow: editor),
          ProfileSections.fitness => FitnessStep(flow: editor),
          ProfileSections.conditions => ConditionsStep(flow: editor),
          _ => GoalStep(flow: editor),
        },
      ),
    );
  }
}
