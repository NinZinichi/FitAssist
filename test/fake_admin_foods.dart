import 'package:fitassist/admin/foods/admin_foods_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens;

/// Pretend foods for the Foods page: no server.
class FakeAdminFoods implements AdminFoodsRepository {
  final details_ = <FoodDetails>[
    const FoodDetails(
      AdminFood(
        id: 1,
        fctId: 'A020',
        version: 'v1',
        cupGrams: 160,
        values: FoodInput(
          name: 'Rice, well-milled, boiled',
          altName: 'Bigas, maputi, sinaing',
          group: 'A',
          ediblePct: 100,
          kcal: 129,
          protein: 2.1,
          carbs: 29.7,
          fat: 0.2,
          fiber: 0.4,
          sugars: 0.1,
          sodium: 1,
          portionGrams: 160,
          portionName: '1 cup',
        ),
      ),
      avoidedBy: 2,
    ),
    const FoodDetails(
      AdminFood(
        id: 2,
        fctId: 'R097',
        version: 'v1',
        edited: true,
        values: FoodInput(
          name: 'Anchovy fry omelet',
          altName: 'Dulong omelet',
          group: 'R',
          kcal: 150,
          protein: 12,
          carbs: 3,
          fat: 10,
          allergens: FoodAllergens(
            contains: ['seafood', 'eggs'],
            mayContain: ['dairy'],
          ),
        ),
      ),
      dishes: ['Dulong omelet'],
    ),
    const FoodDetails(
      AdminFood(
        id: 3,
        addedBy: 'Ana Cruz',
        version: 'v1',
        values: FoodInput(
          name: 'TEST own food',
          group: 'T',
          kcal: 100,
          protein: 5,
          carbs: 20,
          fat: 0,
        ),
      ),
    ),
  ];

  /// Set to make every call fail.
  AuthFailure? failure;

  /// What the page asked for, last.
  FoodsQuery? lastQuery;

  /// What was sent to save, last.
  FoodInput? saved;
  int actions = 0;

  @override
  Future<FoodsPageData> list(FoodsQuery q) async {
    lastQuery = q;
    if (failure != null) throw failure!;
    final all = [
      for (final d in details_)
        if (_matches(d.food, q)) d.food,
    ];
    return FoodsPageData(
      all.skip(q.page * q.pageSize).take(q.pageSize).toList(),
      all.length,
    );
  }

  static bool _matches(AdminFood f, FoodsQuery q) {
    final v = f.values;
    final a = v.allergens;
    return '${v.name} ${v.altName} ${f.fctId}'.toLowerCase().contains(
          q.search.trim().toLowerCase(),
        ) &&
        (q.group == null || v.group == q.group) &&
        (q.source == null || f.source.name == q.source) &&
        (q.shown == null || v.showToUsers == q.shown) &&
        (q.common == null || v.common == q.common) &&
        (q.allergen == null ||
            (q.allergen == FoodsQuery.noTags && a.isEmpty) ||
            a.contains.contains(q.allergen) ||
            a.mayContain.contains(q.allergen));
  }

  @override
  Future<FoodDetails?> details(int id) async {
    if (failure != null) throw failure!;
    return details_.where((d) => d.food.id == id).firstOrNull;
  }

  void _act() {
    actions++;
    if (failure != null) throw failure!;
  }

  @override
  Future<void> add(FoodInput food) async {
    _act();
    saved = food;
    details_.add(
      FoodDetails(
        AdminFood(
          id: 100 + details_.length,
          addedBy: 'Ana Cruz',
          version: 'v1',
          values: food,
        ),
      ),
    );
  }

  @override
  Future<void> save(AdminFood old, FoodInput food) async {
    _act();
    saved = food;
    final i = details_.indexWhere((d) => d.food.id == old.id);
    details_[i] = FoodDetails(
      AdminFood(
        id: old.id,
        fctId: old.fctId,
        edited: old.fctId != null,
        addedBy: old.addedBy,
        cupGrams: old.cupGrams == null ? null : food.portionGrams,
        version: 'v2',
        values: food,
      ),
      dishes: details_[i].dishes,
      avoidedBy: details_[i].avoidedBy,
    );
  }

  @override
  Future<void> delete(int id) async {
    _act();
    details_.removeWhere((d) => d.food.id == id);
  }
}
