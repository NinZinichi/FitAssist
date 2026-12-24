import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/onboarding_options.dart';
import 'onboarding_frame.dart';
import 'plates_panel.dart';
import 'step_host.dart';
import 'widgets/choice_widgets.dart';

/// Mockup 03B: Activity Level (Step 3 of 7).
class ActivityStep extends StatelessWidget {
  const ActivityStep({super.key, required this.flow});
  final StepHost flow;

  @override
  Widget build(BuildContext context) {
    final d = flow.draft;
    return OnboardingFrame(
      flow: flow,
      title: 'Activity Level',
      subtitle: 'Select your typical daily physical activity',
      children: [
        for (final a in ActivityLevels.all) ...[
          SelectCard(
            title: a.label,
            description: a.description,
            selected: d.activityFactor == a.value,
            onTap: () => flow.edit((d) => d.activityFactor = a.value),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// Mockup 04: Fitness Level & Schedule (Step 4 of 7), with the dumbbell
/// weights the user owns (SPEC section 3; not in the mockup).
class FitnessStep extends StatefulWidget {
  const FitnessStep({super.key, required this.flow});
  final StepHost flow;

  @override
  State<FitnessStep> createState() => _FitnessStepState();
}

class _FitnessStepState extends State<FitnessStep> {
  final _custom = TextEditingController();
  String? _customError;

  StepHost get flow => widget.flow;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  void _toggle(double w) => flow.edit((d) {
    if (d.dumbbells.contains(w)) {
      d.dumbbells = [...d.dumbbells]..remove(w);
    } else if (d.dumbbells.length < DumbbellWeights.maxCount) {
      d.dumbbells = [...d.dumbbells, w]..sort();
    }
  });

  void _addCustom() {
    final v = double.tryParse(_custom.text.trim());
    String? error;
    if (v == null) {
      error = 'Type a weight in kg, e.g. 7.5';
    } else if (v < DumbbellWeights.min || v > DumbbellWeights.max) {
      error = 'A dumbbell must be 0.5 to 100 kg';
    } else if ((v * 100).roundToDouble() != v * 100) {
      error = 'Use at most 2 decimals';
    } else if (flow.draft.dumbbells.contains(v)) {
      error = 'Already in your list';
    } else if (flow.draft.dumbbells.length >= DumbbellWeights.maxCount) {
      error = 'You can list up to 20 weights';
    }
    setState(() => _customError = error);
    if (error != null) return;
    _toggle(v!);
    _custom.clear();
  }

  @override
  Widget build(BuildContext context) {
    final d = flow.draft;
    final dumbbells = d.equipment == Equipments.dumbbells;
    final extra = d.dumbbells
        .where((w) => !DumbbellWeights.quickPicks.contains(w))
        .toList();

    return OnboardingFrame(
      flow: flow,
      title: 'Fitness Level & Schedule',
      children: [
        for (final l in FitnessLevels.all) ...[
          SelectCard(
            title: l.label,
            selected: d.fitnessLevel == l.value,
            onTap: () => flow.edit((d) => d.fitnessLevel = l.value),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 10),
        const SectionLabel('Workout Environment'),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final e in Equipments.all) ...[
              if (e != Equipments.all.first) const SizedBox(width: 10),
              Expanded(
                child: PillChoice(
                  label: e.label,
                  height: 56,
                  fontSize: 13.5,
                  selected: d.equipment == e.value,
                  onTap: () => flow.edit((d) {
                    d.equipment = e.value;
                    if (e.value == Equipments.dumbbells) {
                      d.dumbbellKind ??= DumbbellKinds.fixed;
                    }
                  }),
                ),
              ),
            ],
          ],
        ),
        if (dumbbells) ...[
          const SizedBox(height: 12),
          // Fixed or adjustable dumbbells (Allen, 2026-12-19).
          Row(
            children: [
              for (final k in DumbbellKinds.all) ...[
                if (k != DumbbellKinds.all.first) const SizedBox(width: 10),
                Expanded(
                  child: PillChoice(
                    key: Key('kind-${k.value}'),
                    label: k.label,
                    height: 44,
                    fontSize: 13,
                    selected: d.dumbbellKind == k.value,
                    onTap: () => flow.edit((d) => d.dumbbellKind = k.value),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          if (d.dumbbellKind == DumbbellKinds.adjustable)
            PlatesPanel(flow: flow)
          else
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('Your Dumbbells'),
                  const SizedBox(height: 4),
                  const Text(
                    'Weight of one dumbbell. Tap every weight you own.',
                    style: TextStyle(
                      color: AppColors.glowTextMuted,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final w in [...DumbbellWeights.quickPicks, ...extra])
                        PillChoice(
                          key: Key('dumbbell-${_kg(w)}'),
                          label: '${_kg(w)} kg',
                          height: 38,
                          fontSize: 13,
                          selected: d.dumbbells.contains(w),
                          onTap: () => _toggle(w),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('dumbbell-custom'),
                          controller: _custom,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Other weight, e.g. 7.5',
                            isDense: true,
                            errorText: _customError,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                          ),
                          onSubmitted: (_) => _addCustom(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          key: const Key('dumbbell-add'),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.pillFill,
                            side: AppColors.pillLine,
                            minimumSize: const Size(72, 46),
                          ),
                          onPressed: _addCustom,
                          child: const Text('Add'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 20),
        const SectionLabel('Weekly Schedule Availability'),
        const SizedBox(height: 8),
        Center(
          child: Text(
            d.daysPerWeek == null
                ? 'Choose days per week'
                : '${d.daysPerWeek} Days / Week',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: d.daysPerWeek == null
                  ? AppColors.glowTextFaint
                  : AppColors.text,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final n in DaysPerWeek.all) ...[
              if (n != DaysPerWeek.all.first) const SizedBox(width: 8),
              Expanded(
                child: PillChoice(
                  key: Key('days-$n'),
                  label: '${n}d',
                  height: 44,
                  selected: d.daysPerWeek == n,
                  onTap: () => flow.edit((d) => d.daysPerWeek = n),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

String _kg(double w) => kgText(w);

/// Mockup 06: Fitness Goals (Step 6 of 7). Only 3 goals (Allen 2026-12-18).
class GoalStep extends StatelessWidget {
  const GoalStep({super.key, required this.flow});
  final StepHost flow;

  @override
  Widget build(BuildContext context) {
    final d = flow.draft;
    return OnboardingFrame(
      flow: flow,
      title: 'Fitness Goals',
      children: [
        for (final g in Goals.all) ...[
          SelectCard(
            title: g.label,
            selected: d.goal == g.value,
            onTap: () => flow.edit((d) => d.goal = g.value),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
