import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens;
import '../../features/nutrition/presentation/widgets/meal_widgets.dart'
    show AllergenPills;
import '../../features/onboarding/domain/onboarding_options.dart';
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import '../shell/admin_widgets.dart';
import 'admin_foods_repository.dart';
import 'food_rules.dart';

const _muted = TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4);

/// "Seafood / Fish, Eggs", then "May: Dairy" on its own line.
String allergenText(FoodAllergens a) {
  String names(List<String> codes) => codes.map(AllergenPills.label).join(', ');
  return [
    if (a.contains.isNotEmpty) names(a.contains),
    if (a.mayContain.isNotEmpty) 'May: ${names(a.mayContain)}',
  ].join('\n');
}

/// The everyday name with the FNRI name under it, else the food's two names.
Widget _names(FoodInput v) => v.everydayName == null
    ? AdminNames(v.name, v.altName)
    : AdminNames(v.everydayName!, v.name);

/// The list in a wide window. Click a line to open the food.
class FoodTable extends StatelessWidget {
  const FoodTable({super.key, required this.rows, required this.onOpen});

  final List<AdminFood> rows;
  final ValueChanged<AdminFood> onOpen;

  @override
  Widget build(BuildContext context) => AdminTable(
    columns: const [
      ('Name', 9),
      ('Food group', 6),
      ('kcal', 3),
      ('Protein', 3),
      ('Carbs', 3),
      ('Fat', 3),
      ('Allergens', 6),
      ('FNRI ID', 4),
    ],
    rows: [
      for (final f in rows)
        AdminTableRow(
          key: Key('food-${f.id}'),
          onTap: () => onOpen(f),
          cells: [
            _names(f.values),
            AdminTable.cell(labelOf(FoodGroups.all, f.values.group), lines: 2),
            AdminTable.cell(FoodRules.text(f.values.kcal)),
            AdminTable.cell('${FoodRules.text(f.values.protein)} g'),
            AdminTable.cell('${FoodRules.text(f.values.carbs)} g'),
            AdminTable.cell('${FoodRules.text(f.values.fat)} g'),
            AdminTable.cell(allergenText(f.values.allergens), lines: 3),
            _Source(f),
          ],
        ),
    ],
  );
}

/// The FNRI ID (and "edited"), or the admin who added it; "Common" and
/// "Hidden".
class _Source extends StatelessWidget {
  const _Source(this.f);
  final AdminFood f;

  @override
  Widget build(BuildContext context) => Text(
    [
      switch (f.source) {
        FoodSource.fnri => f.fctId!,
        FoodSource.edited => '${f.fctId}, edited',
        FoodSource.added => f.addedByText,
      },
      if (f.values.common) 'Common',
      if (!f.values.showToUsers) 'Hidden from users',
    ].join('\n'),
    style: f.source == FoodSource.fnri ? const TextStyle(fontSize: 13) : _muted,
  );
}

/// One food in a small window.
class FoodCard extends StatelessWidget {
  const FoodCard(this.f, {super.key, required this.onTap});
  final AdminFood f;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = f.values;
    return InfoCard(
      key: Key('food-${f.id}'),
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _names(v),
          const SizedBox(height: 4),
          Text(labelOf(FoodGroups.all, v.group), style: _muted),
          Text(
            '${FoodRules.text(v.kcal)} kcal • '
            'Protein ${FoodRules.text(v.protein)} g • '
            'Carbs ${FoodRules.text(v.carbs)} g • '
            'Fat ${FoodRules.text(v.fat)} g',
            style: _muted,
          ),
          if (!v.allergens.isEmpty) ...[
            const SizedBox(height: 6),
            AllergenPills(allergens: v.allergens),
          ],
          const SizedBox(height: 6),
          _Source(f),
        ],
      ),
    );
  }
}
