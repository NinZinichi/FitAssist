import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/dumbbell_plates.dart';
import '../../../core/utils/ph_date.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../../core/widgets/step_progress.dart';
import '../../auth/domain/auth_repository.dart';
import '../../auth/presentation/verify_code_screen.dart';
import '../../auth/presentation/widgets/auth_page.dart';
import '../domain/body_math.dart';
import '../domain/onboarding_options.dart';
import '../domain/sign_up_draft.dart';
import '../domain/sign_up_flow.dart';
import 'widgets/choice_widgets.dart';

/// Mockup 07: Your Fitness Profile (Step 7 of 7). Finish makes the account
/// and emails the 6-digit code (sign-up order decided 2026-12-18).
/// No daily calories here: only the database works them out, after the
/// account exists (they come on Home, step 2.5).
class SummaryStep extends StatefulWidget {
  const SummaryStep({super.key, required this.flow});
  final SignUpFlow flow;

  @override
  State<SummaryStep> createState() => _SummaryStepState();
}

class _SummaryStepState extends State<SummaryStep> {
  bool _busy = false;
  String? _error;

  SignUpFlow get flow => widget.flow;

  Future<void> _finish() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await flow.finish();
      if (!mounted) return;
      context.push(
        AppRoutes.verifyCode,
        extra: VerifyCodeArgs(email: flow.email, purpose: CodePurpose.signUp),
      );
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = flow.draft;
    final today = PhDate.today();
    final age = d.birthdate == null ? null : PhDate.ageOn(d.birthdate!, today);
    final bmi = d.bmi;
    final heightText = d.heightUnit == 'ft'
        ? '${d.feetText.trim()} ft ${d.inchesText.trim().isEmpty ? '0' : d.inchesText.trim()} in'
        : '${BodyMath.trim1(d.heightCm ?? 0)} cm';
    final dumbbells = d.equipment == Equipments.dumbbells;
    final emailTaken = _error == AuthMessages.emailTaken;

    return AuthPage(
      title: 'Your Fitness Profile',
      onBack: flow.back,
      stepLabel: 'Step ${SignUpDraft.lastStep} of ${SignUpDraft.lastStep}',
      belowTitle: const StepProgress(step: SignUpDraft.lastStep),
      bottom: [
        if (_error != null) ...[
          FormMessage(_error!),
          const SizedBox(height: 12),
          if (emailTaken) ...[
            SecondaryButton(
              label: 'Change email',
              onPressed: () => flow.goToStep(1),
            ),
            const SizedBox(height: 12),
          ],
        ],
        GradientButton(
          key: const Key('finish'),
          label: 'Finish',
          busy: _busy,
          onPressed: _finish,
        ),
        const SizedBox(height: 10),
        const Text(
          'We will email you a 6-digit code to confirm your email.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.glowTextFaint, fontSize: 12),
        ),
      ],
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.fullName,
                          key: const Key('summary-name'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${labelOf(Sexes.all, d.sex)} • $age yrs old • '
                          '$heightText • ${BodyMath.trim1(d.weightKg ?? 0)} kg',
                          key: const Key('summary-bio'),
                          style: const TextStyle(
                            color: AppColors.glowTextMuted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _Badge(labelOf(FitnessLevels.all, d.fitnessLevel)),
                ],
              ),
              const Divider(height: 28),
              Row(
                children: [
                  Expanded(
                    child: _Stat(
                      label: 'BMI',
                      value: bmi?.toStringAsFixed(1) ?? '—',
                      sub: bmi == null ? '' : BodyMath.bmiCategory(bmi),
                    ),
                  ),
                  Container(width: 1, height: 52, color: AppColors.divider),
                  Expanded(
                    child: _Stat(
                      label: 'Activity',
                      value: labelOf(ActivityLevels.all, d.activityFactor),
                      sub: '',
                      small: true,
                    ),
                  ),
                  Container(width: 1, height: 52, color: AppColors.divider),
                  Expanded(
                    child: _Stat(
                      label: 'Schedule',
                      value: '${d.daysPerWeek} days',
                      sub: dumbbells ? 'Dumbbells' : 'Bodyweight',
                    ),
                  ),
                ],
              ),
              if (dumbbells) ...[
                const Divider(height: 28),
                _Line(
                  'Dumbbells',
                  DumbbellPlates.ownedText(
                    adjustable: d.dumbbellKind == DumbbellKinds.adjustable,
                    weights: d.dumbbells,
                    plates: d.plates,
                  ),
                ),
              ],
              const Divider(height: 28),
              _Line('Primary Goal', labelOf(Goals.all, d.goal)),
              const Divider(height: 28),
              _Line(
                'Pain Areas',
                d.noPain || d.painAreas.isEmpty
                    ? 'None'
                    : [
                        for (final p in PainAreas.all)
                          if (d.painAreas.contains(p.value)) p.label,
                      ].join(', '),
              ),
              const Divider(height: 28),
              _Line('Food Allergies', _allergyText(d)),
            ],
          ),
        ),
      ],
    );
  }

  static String _allergyText(SignUpDraft d) {
    if (d.noAllergies) return 'None';
    final parts = [
      for (final a in Allergens.all)
        if (d.allergens.contains(a.value)) a.label,
      for (final o in d.otherAllergies)
        o.foods.isEmpty
            ? o.name
            : '${o.name} (avoid: ${o.foods.map((f) => f.name).join('; ')})',
    ];
    return parts.isEmpty ? 'None' : parts.join(', ');
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: const BoxDecoration(
      border: Border.fromBorderSide(AppColors.pillOutline),
      borderRadius: BorderRadius.all(Radius.circular(20)),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.sub,
    this.small = false,
  });

  final String label;
  final String value;
  final String sub;
  final bool small;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        label,
        style: const TextStyle(
          color: AppColors.glowTextMuted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        value,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: small ? 13 : 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      if (sub.isNotEmpty)
        Text(
          sub,
          style: const TextStyle(color: AppColors.accent, fontSize: 11),
        ),
    ],
  );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionLabel(label),
      const SizedBox(height: 4),
      Text(
        value,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ],
  );
}
