import 'package:fitassist/admin/dishes/admin_dishes_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens;

/// Pretend dishes for the Dishes page: no server. It adds a recipe up the
/// way the database does (formula 6).
class FakeAdminDishes implements AdminDishesRepository {
  static const rice = Ingredient(
    foodId: 1,
    name: 'Rice, well-milled, boiled',
    altName: 'Bigas, maputi, sinaing',
    kcal: 129,
    protein: 2.1,
    carbs: 29.7,
    fat: 0.2,
  );
  static const sauce = Ingredient(
    name: 'TEST sauce',
    kcal: 80,
    protein: 2,
    carbs: 9,
    fat: 4,
    sodium: 0,
    allergens: FoodAllergens(contains: ['dairy'], mayContain: ['peanuts']),
  );

  late final details_ = <DishDetails>[
    _make(1, 'Rice gruel', 'Arroz caldo', 'admin', const [DishLine(rice, 100)]),
    _make(2, 'TEST steak', null, 'Ana Cruz', const [
      DishLine(rice, 100),
      DishLine(sauce, 50),
      DishLine(rice, 20),
    ]),
    _make(3, 'TEST old', null, null, const [DishLine(rice, 50)]),
  ];

  /// Set to make every call fail.
  AuthFailure? failure;

  /// What the page asked for, last.
  DishesQuery? lastQuery;
  List<DishLine>? previewed;
  int previews = 0;

  /// What was sent to save, last.
  DishInput? saved;
  int actions = 0;

  static DishDetails _make(
    int id,
    String name,
    String? alt,
    String? addedBy,
    List<DishLine> lines, {
    String version = 'v1',
  }) => DishDetails(
    AdminDish(
      id: id,
      name: name,
      altName: alt,
      addedBy: addedBy,
      version: version,
      serving: _total(lines),
    ),
    lines,
  );

  static DishServing _total(List<DishLine> lines) {
    double sum(double Function(Ingredient i) v) => double.parse(
      lines
          .fold(0.0, (s, l) => s + v(l.ingredient) * l.grams / 100)
          .toStringAsFixed(2),
    );
    final contains = {
      for (final l in lines) ...l.ingredient.allergens.contains,
    };
    return DishServing(
      grams: lines.fold(0, (s, l) => s + l.grams),
      kcal: sum((i) => i.kcal),
      protein: sum((i) => i.protein),
      carbs: sum((i) => i.carbs),
      fat: sum((i) => i.fat),
      allergens: FoodAllergens(
        contains: [...contains],
        mayContain: [
          ...{for (final l in lines) ...l.ingredient.allergens.mayContain}
              .difference(contains),
        ],
      ),
    );
  }

  static bool _matches(AdminDish d, DishesQuery q) {
    final a = d.serving!.allergens;
    return '${d.name} ${d.altName}'.toLowerCase().contains(
          q.search.trim().toLowerCase(),
        ) &&
        (q.allergen == null ||
            (q.allergen == DishesQuery.noAllergens && a.isEmpty) ||
            a.contains.contains(q.allergen) ||
            a.mayContain.contains(q.allergen));
  }

  @override
  Future<DishesPageData> list(DishesQuery q) async {
    lastQuery = q;
    if (failure != null) throw failure!;
    final all = [
      for (final d in details_)
        if (_matches(d.dish, q)) d.dish,
    ];
    return DishesPageData(
      all.skip(q.page * q.pageSize).take(q.pageSize).toList(),
      all.length,
    );
  }

  @override
  Future<DishDetails?> details(int id) async {
    if (failure != null) throw failure!;
    return details_.where((d) => d.dish.id == id).firstOrNull;
  }

  @override
  Future<DishServing> preview(List<DishLine> lines) async {
    previews++;
    previewed = lines;
    if (failure != null) throw failure!;
    return _total(lines);
  }

  void _act() {
    actions++;
    if (failure != null) throw failure!;
  }

  @override
  Future<void> add(DishInput d) async {
    _act();
    saved = d;
    details_.add(
      _make(100 + details_.length, d.name, d.altName, 'Ana Cruz', d.lines),
    );
  }

  @override
  Future<void> save(AdminDish old, DishInput d) async {
    _act();
    saved = d;
    details_[details_.indexWhere((x) => x.dish.id == old.id)] = _make(
      old.id,
      d.name,
      d.altName,
      old.addedBy,
      d.lines,
      version: 'v2',
    );
  }

  @override
  Future<void> delete(int id) async {
    _act();
    details_.removeWhere((d) => d.dish.id == id);
  }
}
