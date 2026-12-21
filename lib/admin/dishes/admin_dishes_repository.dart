import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens;
import '../foods/admin_foods_repository.dart' show AdminFood;

/// What a dish is made of: a food from the list, or one the admin typed in
/// for this dish only ([foodId] null). Values are per 100 g; null = no data.
@immutable
class Ingredient {
  const Ingredient({
    this.foodId,
    required this.name,
    this.altName,
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.fiber,
    this.sugars,
    this.sodium,
    this.allergens = FoodAllergens.none,
  });

  Ingredient.food(AdminFood f)
    : this(
        foodId: f.id,
        name: f.values.name,
        altName: f.values.altName,
        kcal: f.values.kcal,
        protein: f.values.protein,
        carbs: f.values.carbs,
        fat: f.values.fat,
        fiber: f.values.fiber,
        sugars: f.values.sugars,
        sodium: f.values.sodium,
        allergens: f.values.allergens,
      );

  final int? foodId;
  final String name;

  /// Filipino name; only for foods from the list.
  final String? altName;
  final double kcal;
  final double protein;
  final double carbs;
  final double fat;
  final double? fiber;
  final double? sugars;

  /// Milligrams.
  final double? sodium;
  final FoodAllergens allergens;

  /// Typed in by the admin, not from the food list.
  bool get isOwn => foodId == null;
}

/// One line of a recipe.
@immutable
class DishLine {
  const DishLine(this.ingredient, this.grams);
  final Ingredient ingredient;
  final double grams;
}

/// One serving, worked out by the database.
@immutable
class DishServing {
  const DishServing({
    required this.grams,
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.allergens = FoodAllergens.none,
  });

  final double grams;
  final double kcal;
  final double protein;
  final double carbs;
  final double fat;
  final FoodAllergens allergens;
}

/// A dish in the list and on its page.
class AdminDish {
  const AdminDish({
    required this.id,
    required this.name,
    this.altName,
    required this.version,
    this.serving,
    this.addedBy,
  });

  final int id;
  final String name;

  /// Filipino name.
  final String? altName;

  /// When it was last saved, exactly as the database wrote it. Sent back on
  /// saving, so another admin's change is never overwritten.
  final String version;

  /// Null for a dish without ingredients.
  final DishServing? serving;

  /// The admin who added it; null when that account was deleted.
  final String? addedBy;

  /// "Added by Ana Cruz".
  String get addedByText => 'Added by ${addedBy ?? 'a deleted admin'}';
}

/// A dish's page: the dish and its recipe, in order.
class DishDetails {
  const DishDetails(this.dish, this.lines);
  final AdminDish dish;
  final List<DishLine> lines;
}

/// What the form saves.
class DishInput {
  const DishInput({required this.name, this.altName, required this.lines});
  final String name;
  final String? altName;
  final List<DishLine> lines;
}

/// What the list shows: search, filter and page.
@immutable
class DishesQuery {
  const DishesQuery({
    this.search = '',
    this.allergen,
    this.pageSize = 10,
    this.page = 0,
  });

  /// The allergen filter's choice for dishes without any.
  static const noAllergens = 'none';

  final String search;

  /// An allergen code or [noAllergens].
  final String? allergen;
  final int pageSize;

  /// 0 = the first page.
  final int page;

  bool get hasFilters => search.trim().isNotEmpty || allergen != null;

  /// The same list on another page.
  DishesQuery onPage(int page) => DishesQuery(
    search: search,
    allergen: allergen,
    pageSize: pageSize,
    page: page,
  );

  /// A change of search, filter or page size: back to the first page.
  DishesQuery change({
    String? search,
    int? pageSize,
    ValueGetter<String?>? allergen,
  }) => DishesQuery(
    search: search ?? this.search,
    allergen: allergen == null ? this.allergen : allergen(),
    pageSize: pageSize ?? this.pageSize,
  );
}

/// One page of the list, and how many dishes match in all.
class DishesPageData {
  const DishesPageData(this.rows, this.total);
  final List<AdminDish> rows;
  final int total;
}

/// The Dishes page's server calls. Every method throws an AuthFailure with
/// plain words when it fails.
abstract class AdminDishesRepository {
  Future<DishesPageData> list(DishesQuery query);

  /// Null when the dish no longer exists.
  Future<DishDetails?> details(int id);

  /// What one serving of [lines] comes to; nothing is saved.
  Future<DishServing> preview(List<DishLine> lines);

  Future<void> add(DishInput dish);

  /// Refused when someone else changed [old] after it was opened.
  Future<void> save(AdminDish old, DishInput dish);

  Future<void> delete(int id);
}

/// admin_app.dart gives the real one; tests give a pretend one.
final adminDishesRepositoryProvider = Provider<AdminDishesRepository>(
  (ref) => throw UnimplementedError('Set adminDishesRepositoryProvider'),
);

/// The list's search, filter and page, kept while a dish's page is open.
final dishesQueryProvider = NotifierProvider<DishesQueryNotifier, DishesQuery>(
  DishesQueryNotifier.new,
);

class DishesQueryNotifier extends Notifier<DishesQuery> {
  @override
  DishesQuery build() => const DishesQuery();

  void set(DishesQuery query) => state = query;
}
