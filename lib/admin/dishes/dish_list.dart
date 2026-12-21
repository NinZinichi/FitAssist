import 'package:material_ui/material_ui.dart';

import '../../features/nutrition/presentation/widgets/meal_widgets.dart'
    show AllergenPills;
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import '../foods/food_form_parts.dart' show adminMuted;
import '../foods/food_list.dart' show allergenText;
import '../foods/food_rules.dart';
import '../shell/admin_widgets.dart';
import 'admin_dishes_repository.dart';

String _g(double? v) => v == null ? '–' : '${FoodRules.text(v)} g';

/// The list in a wide window. Click a line to open the dish.
class DishTable extends StatelessWidget {
  const DishTable({super.key, required this.rows, required this.onOpen});

  final List<AdminDish> rows;
  final ValueChanged<AdminDish> onOpen;

  @override
  Widget build(BuildContext context) => AdminTable(
    columns: const [
      ('Name', 9),
      ('Serving', 3),
      ('kcal', 3),
      ('Protein', 3),
      ('Carbs', 3),
      ('Fat', 3),
      ('Allergens', 6),
      ('Added by', 5),
    ],
    rows: [
      for (final d in rows)
        AdminTableRow(
          key: Key('dish-${d.id}'),
          onTap: () => onOpen(d),
          cells: [
            AdminNames(d.name, d.altName),
            AdminTable.cell(_g(d.serving?.grams)),
            AdminTable.cell(
              d.serving == null ? '–' : FoodRules.text(d.serving!.kcal),
            ),
            AdminTable.cell(_g(d.serving?.protein)),
            AdminTable.cell(_g(d.serving?.carbs)),
            AdminTable.cell(_g(d.serving?.fat)),
            AdminTable.cell(
              d.serving == null ? '' : allergenText(d.serving!.allergens),
              lines: 3,
            ),
            Text(d.addedByText, style: adminMuted),
          ],
        ),
    ],
  );
}

/// One dish in a small window.
class DishCard extends StatelessWidget {
  const DishCard(this.d, {super.key, required this.onTap});
  final AdminDish d;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = d.serving;
    return InfoCard(
      key: Key('dish-${d.id}'),
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminNames(d.name, d.altName),
          const SizedBox(height: 4),
          Text(
            s == null
                ? 'No ingredients'
                : '${_g(s.grams)} • ${FoodRules.text(s.kcal)} kcal • '
                      'Protein ${_g(s.protein)} • Carbs ${_g(s.carbs)} • '
                      'Fat ${_g(s.fat)}',
            style: adminMuted,
          ),
          if (s != null && !s.allergens.isEmpty) ...[
            const SizedBox(height: 6),
            AllergenPills(allergens: s.allergens),
          ],
          const SizedBox(height: 6),
          Text(d.addedByText, style: adminMuted),
        ],
      ),
    );
  }
}
