import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../features/nutrition/presentation/widgets/meal_widgets.dart'
    show AllergenPills;
import '../../features/onboarding/domain/onboarding_options.dart';
import '../../features/profile/presentation/widgets/profile_widgets.dart';
import 'admin_foods_repository.dart';
import 'food_rules.dart';

const _muted = TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4);

/// The list in a wide window. Click a line to open the food.
class FoodTable extends StatelessWidget {
  const FoodTable({super.key, required this.rows, required this.onOpen});

  final List<AdminFood> rows;
  final ValueChanged<AdminFood> onOpen;

  static Widget _line(List<Widget> cells) {
    const flex = [9, 6, 3, 3, 3, 3, 6, 4];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      child: Row(
        children: [
          for (final (i, c) in cells.indexed)
            Expanded(
              flex: flex[i],
              child: Padding(
                padding: const EdgeInsets.only(right: 10),
                child: c,
              ),
            ),
        ],
      ),
    );
  }

  static Widget _cell(String text, {int lines = 1}) => Text(
    text,
    maxLines: lines,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(fontSize: 13),
  );

  static String _allergens(AdminFood f) {
    String names(List<String> codes) =>
        codes.map(AllergenPills.label).join(', ');
    final a = f.values.allergens;
    return [
      if (a.contains.isNotEmpty) names(a.contains),
      if (a.mayContain.isNotEmpty) 'May: ${names(a.mayContain)}',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) => InfoCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _line([
          for (final h in const [
            'Name',
            'Food group',
            'kcal',
            'Protein',
            'Carbs',
            'Fat',
            'Allergens',
            'FNRI ID',
          ])
            Text(
              h,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
        ]),
        for (final f in rows) ...[
          const Divider(height: 1),
          InkWell(
            key: Key('food-${f.id}'),
            onTap: () => onOpen(f),
            child: _line([
              _Names(f),
              _cell(labelOf(FoodGroups.all, f.values.group), lines: 2),
              _cell(FoodRules.text(f.values.kcal)),
              _cell('${FoodRules.text(f.values.protein)} g'),
              _cell('${FoodRules.text(f.values.carbs)} g'),
              _cell('${FoodRules.text(f.values.fat)} g'),
              _cell(_allergens(f), lines: 3),
              _Source(f),
            ]),
          ),
        ],
      ],
    ),
  );
}

class _Names extends StatelessWidget {
  const _Names(this.f);
  final AdminFood f;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        f.values.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
      ),
      if (f.values.altName != null)
        Text(
          f.values.altName!,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: _muted,
        ),
    ],
  );
}

/// The FNRI ID (and "edited"), or the admin who added it.
class _Source extends StatelessWidget {
  const _Source(this.f);
  final AdminFood f;

  @override
  Widget build(BuildContext context) => Text(
    switch (f.source) {
      FoodSource.fnri => f.fctId!,
      FoodSource.edited => '${f.fctId}, edited',
      FoodSource.added => f.addedByText,
    },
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
          _Names(f),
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
