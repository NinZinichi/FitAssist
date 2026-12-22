import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/gradient_button.dart';
import '../auth/admin_card.dart' show AdminLink;
import '../foods/food_form_parts.dart';
import '../shell/admin_widgets.dart';
import 'admin_workouts_repository.dart';

/// The days of a level + equipment while a routine picks its own.
class DaysForm {
  DaysForm(this.slots, {this.routineId})
    : picked = {
        for (final s in slots)
          if (routineId != null && s.routine?.id == routineId) (s.plan, s.day),
      };

  final List<PlanDay> slots;

  /// The open routine; null = a new one.
  final int? routineId;

  /// (days a week, day).
  final Set<(int, int)> picked;

  static const plans = [3, 4, 5, 6, 7];

  /// Another routine that keeps this day, or null.
  RoutineRef? other(PlanDay s) =>
      picked.contains((s.plan, s.day)) || s.routine?.id == routineId
      ? null
      : s.routine;

  int workouts(int plan) => slots
      .where(
        (s) =>
            s.plan == plan &&
            (picked.contains((s.plan, s.day)) || other(s) != null),
      )
      .length;

  /// Every plan keeps exactly its number of workout days.
  String? error(int plan) {
    final n = workouts(plan);
    return n == plan
        ? null
        : n < plan
        ? 'Needs ${plan - n} more'
        : '${n - plan} too many';
  }

  bool get ok => plans.every((p) => error(p) == null);

  List<PlanDay> get value => [
    for (final s in slots)
      if (picked.contains((s.plan, s.day))) s,
  ];

  String get state =>
      (picked.map((p) => '${p.$1}/${p.$2}').toList()..sort()).join(',');
}

/// For each plan (3 to 7 days a week), which of the 7 days this routine has.
class DaysCard extends StatelessWidget {
  const DaysCard(this.form, {super.key, required this.onChanged});

  final DaysForm form;
  final VoidCallback onChanged;

  Future<void> _tap(BuildContext context, PlanDay s) async {
    final key = (s.plan, s.day);
    final other = form.other(s);
    if (form.picked.contains(key)) {
      form.picked.remove(key);
    } else {
      if (other != null) {
        final yes = await showDialog<bool>(
          context: context,
          builder: (_) => _ReplaceDialog(s, other),
        );
        if (yes != true) return;
      }
      form.picked.add(key);
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) => FormCard('Days', [
    const Text(
      'Tap the days this routine is done. A day that no routine has is a '
      'rest day. Without any days the routine is only saved, and users do '
      'not see it.',
      style: adminMuted,
    ),
    for (final plan in DaysForm.plans)
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            children: [
              Text(
                '$plan days a week',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '${form.workouts(plan)} of $plan workout days'
                '${form.error(plan) == null ? '' : ' • ${form.error(plan)}'}',
                key: Key('plan-$plan'),
                style: TextStyle(
                  color: form.error(plan) == null
                      ? AppColors.textMuted
                      : AppColors.error,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in form.slots)
                if (s.plan == plan)
                  _DayButton(
                    key: Key('day-$plan-${s.day}'),
                    day: s.day,
                    mine: form.picked.contains((s.plan, s.day)),
                    other: form.other(s),
                    onPressed: () => _tap(context, s),
                  ),
            ],
          ),
        ],
      ),
  ]);
}

/// "Day 1" with who has it: this routine (indigo), another one, or rest.
class _DayButton extends StatelessWidget {
  const _DayButton({
    super.key,
    required this.day,
    required this.mine,
    required this.other,
    required this.onPressed,
  });

  final int day;
  final bool mine;
  final RoutineRef? other;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: mine,
    child: TextButton(
      style: TextButton.styleFrom(
        backgroundColor: mine
            ? AppColors.buttonGradient.colors.first
            : other != null
            ? AppColors.buttonFill
            : AppColors.background,
        foregroundColor: mine || other != null
            ? AppColors.text
            : AppColors.textMuted,
        fixedSize: const Size(68, 50),
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Day $day',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
          Text(
            mine ? 'This one' : other?.short ?? 'Rest',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}

class _ReplaceDialog extends StatelessWidget {
  const _ReplaceDialog(this.slot, this.other);
  final PlanDay slot;
  final RoutineRef other;

  @override
  Widget build(BuildContext context) => AdminDialog(
    title: 'Replace it?',
    children: [
      Text(
        'Day ${slot.day} of the ${slot.plan}-day plan belongs to '
        '${other.short}${other.title == null ? '' : ' (${other.title})'}. '
        'After saving, users get this routine on that day instead.',
        style: adminMuted,
      ),
      const SizedBox(height: 20),
      GradientButton(
        label: 'Replace',
        onPressed: () => Navigator.of(context).pop(true),
      ),
      const SizedBox(height: 6),
      AdminLink(
        label: 'Cancel',
        onPressed: () => Navigator.of(context).pop(false),
      ),
    ],
  );
}
