import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/ph_date.dart';
import '../../../core/widgets/glow_background.dart';
import '../domain/body_math.dart';
import '../domain/onboarding_options.dart';
import 'onboarding_frame.dart';
import 'step_host.dart';
import 'widgets/choice_widgets.dart';

/// Mockup 03: Physical Characteristics (Step 2 of 7).
/// SPEC changes: birthdate (18+) instead of age; BMI groups are WHO
/// Asia-Pacific; height in cm or ft/in, always saved in cm.
class BodyStep extends StatefulWidget {
  const BodyStep({super.key, required this.flow});
  final StepHost flow;

  @override
  State<BodyStep> createState() => _BodyStepState();
}

class _BodyStepState extends State<BodyStep> {
  late final _cm = TextEditingController(text: flow.draft.heightCmText);
  late final _ft = TextEditingController(text: flow.draft.feetText);
  late final _in = TextEditingController(text: flow.draft.inchesText);
  late final _kg = TextEditingController(text: flow.draft.weightText);

  /// Red messages show for a box only after the user typed in it.
  final _touched = <String>{};

  StepHost get flow => widget.flow;

  @override
  void dispose() {
    for (final c in [_cm, _ft, _in, _kg]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setUnit(String unit) {
    final d = flow.draft;
    if (d.heightUnit == unit) return;
    // Carry the height over to the other boxes.
    final h = d.heightCm;
    flow.edit((d) {
      d.heightUnit = unit;
      if (h != null && BodyMath.heightOk(h)) {
        if (unit == 'ft') {
          final (ft, inches) = BodyMath.feetInchesFromCm(h);
          d.feetText = '$ft';
          d.inchesText = '$inches';
        } else {
          d.heightCmText = BodyMath.trim1(h);
        }
      }
    });
    _ft.text = flow.draft.feetText;
    _in.text = flow.draft.inchesText;
    _cm.text = flow.draft.heightCmText;
  }

  Future<void> _pickBirthdate() async {
    FocusScope.of(context).unfocus();
    final today = PhDate.today();
    final last = PhDate.latestAdultBirthdate(today);
    final current = flow.draft.birthdate;
    final picked = await showDatePicker(
      context: context,
      helpText: 'Your birthdate',
      initialDate: _local(
        current != null && !current.isAfter(last) ? current : last,
      ),
      firstDate: _local(PhDate.earliestBirthdate),
      lastDate: _local(last),
      initialDatePickerMode: current == null
          ? DatePickerMode.year
          : DatePickerMode.day,
      fieldHintText: 'mm/dd/yyyy',
    );
    if (picked == null) return;
    _touched.add('birthdate');
    flow.edit(
      (d) => d.birthdate = PhDate.day(picked.year, picked.month, picked.day),
    );
  }

  static DateTime _local(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  Widget build(BuildContext context) {
    final d = flow.draft;
    final today = PhDate.today();
    final birthdateError = _touched.contains('birthdate')
        ? d.birthdateProblem(today)
        : null;
    final heightError = _touched.contains('height') ? d.heightProblem : null;
    final weightError = _touched.contains('weight') ? d.weightProblem : null;

    return OnboardingFrame(
      flow: flow,
      title: 'Physical Characteristics',
      children: [
        Row(
          children: [
            for (final s in Sexes.all) ...[
              if (s != Sexes.all.first) const SizedBox(width: 10),
              Expanded(
                child: PillChoice(
                  key: Key('sex-${s.value}'),
                  label: s.label.toUpperCase(),
                  height: 50,
                  fontSize: 15,
                  selected: d.sex == s.value,
                  onTap: () => flow.edit((d) => d.sex = s.value),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 18),
        // Height unit at the top, centred over the Height column.
        Center(
          child: _UnitSwitch(unit: d.heightUnit, onChanged: _setUnit),
        ),
        const SizedBox(height: 10),
        // Mockup 03: Age | Height | Weight in one row (Birthdate replaces Age).
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _FieldColumn(
                label: 'Birthdate',
                child: _BirthdateBox(
                  birthdate: d.birthdate,
                  age: d.birthdate == null
                      ? null
                      : PhDate.ageOn(d.birthdate!, today),
                  error: birthdateError,
                  onTap: _pickBirthdate,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FieldColumn(
                label: 'Height',
                child: d.heightUnit == 'cm'
                    ? _NumberBox(
                        fieldKey: const Key('height-cm'),
                        controller: _cm,
                        hint: 'e.g. 165',
                        suffix: 'cm',
                        decimal: true,
                        error: heightError,
                        onChanged: (v) {
                          _touched.add('height');
                          flow.edit((d) => d.heightCmText = v);
                        },
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _NumberBox(
                              fieldKey: const Key('height-ft'),
                              controller: _ft,
                              hint: '5',
                              suffix: 'ft',
                              compact: true,
                              maxLength: 1,
                              error: heightError,
                              onChanged: (v) {
                                _touched.add('height');
                                flow.edit((d) => d.feetText = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _NumberBox(
                              fieldKey: const Key('height-in'),
                              controller: _in,
                              hint: '7',
                              suffix: 'in',
                              compact: true,
                              maxLength: 2,
                              error: heightError == null ? null : '',
                              onChanged: (v) {
                                _touched.add('height');
                                flow.edit((d) => d.inchesText = v);
                              },
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FieldColumn(
                label: 'Weight',
                child: _NumberBox(
                  fieldKey: const Key('weight'),
                  controller: _kg,
                  hint: 'e.g. 60',
                  suffix: 'kg',
                  decimal: true,
                  compact: true,
                  error: weightError,
                  onChanged: (v) {
                    _touched.add('weight');
                    flow.edit((d) => d.weightText = v);
                  },
                ),
              ),
            ),
          ],
        ),
        if (d.heightUnit == 'ft' && d.heightProblem == null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Center(
              child: Text(
                'Saved as ${BodyMath.trim1(d.heightCm!)} cm',
                style: const TextStyle(
                  color: AppColors.glowTextMuted,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
        BmiCard(bmi: d.bmi),
      ],
    );
  }
}

class _BirthdateBox extends StatelessWidget {
  const _BirthdateBox({
    required this.birthdate,
    required this.age,
    required this.error,
    required this.onTap,
  });

  final DateTime? birthdate;
  final int? age;
  final String? error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = birthdate;
    return InkWell(
      key: const Key('birthdate'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radius),
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          isDense: true,
          errorText: error,
          errorMaxLines: 3,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 14,
          ),
        ),
        // Narrow box: the date on one line (shrinks to fit), age below.
        child: b == null
            ? const Text(
                'Choose',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.glowTextFaint,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      DateFormat('MMM d, y').format(b),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '$age yrs old',
                    style: const TextStyle(
                      color: AppColors.glowTextMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _UnitSwitch extends StatelessWidget {
  const _UnitSwitch({required this.unit, required this.onChanged});
  final String unit;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget option(String value, String label) {
      final on = unit == value;
      return GestureDetector(
        key: Key('unit-$value'),
        onTap: () => onChanged(value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: on ? AppColors.text : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: on ? AppColors.background : AppColors.glowTextMuted,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        gradient: GlowBackground.cardGradientOf(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [option('cm', 'cm'), option('ft', 'ft / in')],
      ),
    );
  }
}

class _NumberBox extends StatelessWidget {
  const _NumberBox({
    required this.fieldKey,
    required this.controller,
    required this.hint,
    required this.suffix,
    required this.onChanged,
    this.decimal = false,
    this.maxLength = 5,
    this.error,
    this.compact = false,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String hint;
  final String suffix;
  final ValueChanged<String> onChanged;
  final bool decimal;
  final int maxLength;
  final String? error;

  /// Smaller side padding, for boxes in a narrow column.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          decimal ? RegExp(r'^\d*\.?\d?') : RegExp(r'^\d*'),
        ),
        LengthLimitingTextInputFormatter(maxLength),
      ],
      onChanged: onChanged,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: hint,
        errorText: error,
        errorMaxLines: 2,
        isDense: true,
        suffixText: suffix,
        suffixStyle: const TextStyle(color: AppColors.glowTextMuted),
        contentPadding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 14,
          vertical: 14,
        ),
      ),
    );
  }
}

/// Live BMI with WHO Asia-Pacific groups (SPEC section 3, formula 1).
class BmiCard extends StatelessWidget {
  const BmiCard({super.key, required this.bmi});

  /// Null until height and weight are both filled in correctly.
  final double? bmi;

  // The bar runs from 15 to 30 BMI.
  static const _low = 15.0;
  static const _high = 30.0;

  @override
  Widget build(BuildContext context) {
    final b = bmi;
    final category = b == null ? null : BodyMath.bmiCategory(b);
    final fill = b == null ? 0.0 : ((b - _low) / (_high - _low)).clamp(0, 1);

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Body Mass Index (BMI)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
              if (category != null)
                Container(
                  key: const Key('bmi-category'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: const BoxDecoration(
                    border: Border.fromBorderSide(AppColors.pillOutline),
                    borderRadius: BorderRadius.all(Radius.circular(20)),
                  ),
                  child: Text(
                    category,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            b == null ? '—' : b.toStringAsFixed(1),
            key: const Key('bmi-value'),
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800),
          ),
          if (b == null)
            const Text(
              'Enter your height and weight to see your BMI.',
              style: TextStyle(color: AppColors.glowTextMuted, fontSize: 12),
            ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fill.toDouble(),
              minHeight: 8,
              backgroundColor: AppColors.glowTrack,
            ),
          ),
          const SizedBox(height: 6),
          const Row(
            children: [
              _Tick('Under (<18.5)'),
              _Tick('Normal'),
              _Tick('Over (23+)'),
              _Tick('Obese (25+)'),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            '•  < 18.5 — Underweight\n'
            '•  18.5 – 22.9 — Normal Weight\n'
            '•  23.0 – 24.9 — Overweight\n'
            '•  25.0+ — Obese',
            style: TextStyle(
              color: AppColors.glowTextMuted,
              fontSize: 12,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'WHO Asia-Pacific groups',
            style: TextStyle(color: AppColors.glowTextFaint, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _Tick extends StatelessWidget {
  const _Tick(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Expanded(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: const TextStyle(color: AppColors.glowTextFaint, fontSize: 10),
      ),
    ),
  );
}

/// A label above one box in the Birthdate | Height | Weight row.
class _FieldColumn extends StatelessWidget {
  const _FieldColumn({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [SectionLabel(label), const SizedBox(height: 6), child],
  );
}
