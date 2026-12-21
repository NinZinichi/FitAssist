import 'package:material_ui/material_ui.dart';

import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens;
import '../auth/admin_card.dart' show AdminLink;
import '../foods/food_form_parts.dart';
import '../foods/food_rules.dart';
import '../shell/admin_widgets.dart';
import 'admin_dishes_repository.dart';

/// An ingredient that is not in the food list, typed in for this dish only
/// (Allen, 2026-12-21). Gives back the [Ingredient], or null on Cancel.
class OwnIngredientDialog extends StatefulWidget {
  const OwnIngredientDialog({super.key, this.old, this.name = ''});

  /// The one to change; null = a new one.
  final Ingredient? old;

  /// What was typed in the search box.
  final String name;

  @override
  State<OwnIngredientDialog> createState() => _OwnIngredientDialogState();
}

class _OwnIngredientDialogState extends State<OwnIngredientDialog> {
  static TextEditingController _box(double? v) =>
      TextEditingController(text: FoodRules.text(v));

  late final _name = TextEditingController(
    text: widget.old?.name ?? widget.name.trim(),
  );
  late final _kcal = _box(widget.old?.kcal);
  late final _protein = _box(widget.old?.protein);
  late final _carbs = _box(widget.old?.carbs);
  late final _fat = _box(widget.old?.fat);
  late final _fiber = _box(widget.old?.fiber);
  late final _sugars = _box(widget.old?.sugars);
  late final _sodium = _box(widget.old?.sodium);
  late FoodAllergens _tags = widget.old?.allergens ?? FoodAllergens.none;
  bool _tried = false;

  /// The number boxes: label, key, box, most allowed, needed.
  late final _numbers = [
    ('Calories (kcal)', 'kcal', _kcal, 900.0, true),
    ('Protein (g)', 'protein', _protein, 100.0, true),
    ('Carbohydrate, total (g)', 'carbs', _carbs, 100.0, true),
    ('Fat (g)', 'fat', _fat, 100.0, true),
    ('Fiber (g)', 'fiber', _fiber, 100.0, false),
    ('Sugars (g)', 'sugars', _sugars, 100.0, false),
    ('Sodium (mg)', 'sodium', _sodium, 100000.0, false),
  ];

  @override
  void dispose() {
    _name.dispose();
    for (final n in _numbers) {
      n.$3.dispose();
    }
    super.dispose();
  }

  void _edited([String? _]) => setState(() {});

  String? get _nameError => FoodRules.name(_name.text);

  static String? _error(TextEditingController c, double max, bool required) =>
      FoodRules.amount(c.text, max: max, required: required);

  String? get _totalError {
    final p = FoodRules.number(_protein.text);
    final c = FoodRules.number(_carbs.text);
    final f = FoodRules.number(_fat.text);
    return p == null || c == null || f == null
        ? null
        : FoodRules.total(p, c, f);
  }

  void _submit() {
    setState(() => _tried = true);
    final ok =
        _nameError == null &&
        _totalError == null &&
        _numbers.every((n) => _error(n.$3, n.$4, n.$5) == null);
    if (!ok) return;
    Navigator.of(context).pop(
      Ingredient(
        name: _name.text.trim(),
        kcal: FoodRules.number(_kcal.text)!,
        protein: FoodRules.number(_protein.text)!,
        carbs: FoodRules.number(_carbs.text)!,
        fat: FoodRules.number(_fat.text)!,
        fiber: FoodRules.number(_fiber.text),
        sugars: FoodRules.number(_sugars.text),
        sodium: FoodRules.number(_sodium.text),
        allergens: _tags,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    final warnings = FoodRules.warnings(
      kcal: FoodRules.number(_kcal.text),
      protein: FoodRules.number(_protein.text),
      carbs: FoodRules.number(_carbs.text),
      fat: FoodRules.number(_fat.text),
      fiber: FoodRules.number(_fiber.text),
      sugars: FoodRules.number(_sugars.text),
    );
    return AdminDialog(
      title: widget.old == null ? 'Add my own ingredient' : 'Edit ingredient',
      children: [
        const Text(
          'For this dish only. It is not added to the food list. Type the '
          'values for 100 g. Leave an optional box empty when there is no '
          'data; 0 means it really has none.',
          style: adminMuted,
        ),
        gap,
        LabeledField(
          label: 'Name',
          controller: _name,
          fieldKey: const Key('own-name'),
          error: _tried ? _nameError : null,
          onChanged: _edited,
        ),
        for (final (label, key, box, max, required) in _numbers) ...[
          gap,
          AmountField(
            label: label,
            controller: box,
            fieldKey: Key('own-$key'),
            error: _error(box, max, required),
            tried: _tried,
            required: required,
            onChanged: _edited,
          ),
        ],
        if (_totalError != null) ...[gap, FormMessage(_totalError!)],
        for (final w in warnings) ...[gap, WarningText(w)],
        const SizedBox(height: 20),
        const Text(
          'Allergens',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        gap,
        AllergenTagPicker(
          value: _tags,
          onChanged: (t) => setState(() => _tags = t),
        ),
        const SizedBox(height: 20),
        GradientButton(
          key: const Key('own-done'),
          label: widget.old == null ? 'Add to Dish' : 'Done',
          onPressed: _submit,
        ),
        const SizedBox(height: 6),
        AdminLink(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
