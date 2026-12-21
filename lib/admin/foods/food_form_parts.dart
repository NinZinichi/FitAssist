import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens;
import '../../features/onboarding/domain/onboarding_options.dart';
import '../../features/profile/presentation/widgets/profile_widgets.dart';

/// Parts shared by the food form and the dish form.

const adminMuted = TextStyle(
  color: AppColors.textMuted,
  fontSize: 13,
  height: 1.5,
);

/// Something that looks like a typing mistake but can be right.
class WarningText extends StatelessWidget {
  const WarningText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    '⚠ $text',
    style: const TextStyle(color: AppColors.allergen, fontSize: 13),
  );
}

/// A card with a title and space between its parts.
class FormCard extends StatelessWidget {
  const FormCard(this.title, this.children, {super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => InfoCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        for (final c in children) ...[const SizedBox(height: 14), c],
      ],
    ),
  );
}

/// Only digits and a point, at most 9.
final amountFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
  LengthLimitingTextInputFormatter(9),
];

/// A box for a number. One that is still empty turns red only after a try to
/// save ([tried]).
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.label,
    required this.controller,
    required this.error,
    required this.tried,
    required this.onChanged,
    this.fieldKey,
    this.required = false,
  });

  final String label;
  final TextEditingController controller;
  final String? error;
  final bool tried;
  final ValueChanged<String> onChanged;
  final Key? fieldKey;
  final bool required;

  @override
  Widget build(BuildContext context) => LabeledField(
    label: label,
    optional: !required,
    controller: controller,
    fieldKey: fieldKey,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: amountFormatters,
    error: tried || controller.text.isNotEmpty ? error : null,
    onChanged: onChanged,
  );
}

/// How a food is tagged for one allergen.
enum AllergenTag {
  off('Off'),
  mayContain('May contain'),
  contains('Contains');

  const AllergenTag(this.label);
  final String label;

  static AllergenTag of(FoodAllergens a, String allergen) =>
      a.contains.contains(allergen)
      ? contains
      : a.mayContain.contains(allergen)
      ? mayContain
      : off;
}

/// Each allergen with Off / May contain / Contains.
class AllergenTagPicker extends StatelessWidget {
  const AllergenTagPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final FoodAllergens value;
  final ValueChanged<FoodAllergens> onChanged;

  void _set(String allergen, AllergenTag tag) {
    List<String> tagged(AllergenTag t) => [
      for (final a in Allergens.all)
        if ((a.value == allergen ? tag : AllergenTag.of(value, a.value)) == t)
          a.value,
    ];
    onChanged(
      FoodAllergens(
        contains: tagged(AllergenTag.contains),
        mayContain: tagged(AllergenTag.mayContain),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Off does not mean safe, only that none is known.',
        style: adminMuted,
      ),
      for (final a in Allergens.all) ...[
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 110,
              child: Text(
                a.label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in AllergenTag.values)
                  _TagButton(
                    key: Key('tag-${a.value}-${t.name}'),
                    label: t.label,
                    selected: AllergenTag.of(value, a.value) == t,
                    onPressed: () => _set(a.value, t),
                  ),
              ],
            ),
          ],
        ),
      ],
    ],
  );
}

/// Off / May contain / Contains: the chosen one is indigo.
class _TagButton extends StatelessWidget {
  const _TagButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: TextButton(
      style: TextButton.styleFrom(
        backgroundColor: selected
            ? AppColors.buttonGradient.colors.first
            : AppColors.buttonFill,
        foregroundColor: selected ? AppColors.text : AppColors.textMuted,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 11),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
      onPressed: onPressed,
      child: Text(label),
    ),
  );
}
