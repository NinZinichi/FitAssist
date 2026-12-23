import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens, Portion;
import '../../features/onboarding/domain/onboarding_options.dart' show Choice;

/// The 17 FNRI food groups, same list as the database table food_groups.
abstract final class FoodGroups {
  static const all = [
    Choice('A', 'Cereals and Products'),
    Choice('B', 'Starchy Roots, Tubers and Products'),
    Choice('C', 'Nuts, Dried Beans, Seeds and Products'),
    Choice('D', 'Vegetables and Products'),
    Choice('E', 'Fruits and Products'),
    Choice('F', 'Meat and Other Animals and Products'),
    Choice('G', 'Finfish, Shellfish and Other Aquatic Animals and Products'),
    Choice('H', 'Eggs and Products'),
    Choice('J', 'Milk and Products'),
    Choice('K', 'Fats and Oils'),
    Choice('M', 'Sugar, Syrup and Confectionery'),
    Choice('N', 'Condiments and Spices'),
    Choice('P', 'Alcoholic Beverages'),
    Choice('Q', 'Non-Alcoholic Beverages'),
    Choice('R', 'Combination Foods/Mixed Dishes'),
    Choice('S', 'Baby Foods'),
    Choice('T', 'Miscellaneous'),
  ];
}

/// Where a food comes from.
enum FoodSource {
  fnri('FNRI'),
  edited('FNRI, edited'),
  added('Added by an admin');

  const FoodSource(this.label);
  final String label;
}

/// What the food form saves. Values are per 100 g of the part you eat;
/// null = no data, never 0.
@immutable
class FoodInput {
  const FoodInput({
    required this.name,
    this.altName,
    required this.group,
    this.ediblePct,
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.fiber,
    this.sugars,
    this.sodium,
    this.allergens = FoodAllergens.none,
    this.portionGrams,
    this.portionName,
    this.showToUsers = true,
    this.everydayName,
    this.everydayNameEn,
    this.searchWords,
    this.common = false,
    this.morePortions = const [],
  });

  final String name;

  /// Filipino name.
  final String? altName;

  /// A code from [FoodGroups].
  final String group;
  final double? ediblePct;
  final double kcal;
  final double protein;

  /// Total carbohydrate.
  final double carbs;
  final double fat;
  final double? fiber;
  final double? sugars;

  /// Milligrams.
  final double? sodium;
  final FoodAllergens allergens;

  /// Grams filled in when the food is added to a dish; null = none set.
  final double? portionGrams;

  /// What those grams are, e.g. "1 piece".
  final String? portionName;

  /// Off = not in the users' food search. Dishes can still use it.
  final bool showToUsers;

  /// The big name users see ("Kanin"); null = the names above.
  final String? everydayName;

  /// The small name under it ("White rice, cooked").
  final String? everydayNameEn;

  /// What people type, separated by commas; never shown to users.
  final String? searchWords;

  /// Common foods come first in the users' search.
  final bool common;

  /// Other sizes to tap besides the usual portion.
  final List<Portion> morePortions;
}

/// A food in the list and on its page.
class AdminFood {
  const AdminFood({
    required this.id,
    required this.values,
    required this.version,
    this.fctId,
    this.edited = false,
    this.addedBy,
    this.cupGrams,
  });

  final int id;
  final FoodInput values;

  /// When it was last saved, exactly as the database wrote it. Sent back on
  /// saving, so another admin's change is never overwritten.
  final String version;

  /// FNRI ID, e.g. A001; null for foods an admin added.
  final String? fctId;

  /// An FNRI food an admin changed.
  final bool edited;

  /// The name of the admin who added it; null for FNRI foods, and when that
  /// admin's account was deleted.
  final String? addedBy;

  /// "Added by Ana Cruz".
  String get addedByText => 'Added by ${addedBy ?? 'a deleted admin'}';

  /// Grams in 1 cup; only white rice (A020) has one. Always its usual
  /// portion (formula 8).
  final double? cupGrams;

  FoodSource get source => fctId == null
      ? FoodSource.added
      : edited
      ? FoodSource.edited
      : FoodSource.fnri;
}

/// A food's page: the food and what uses it.
class FoodDetails {
  const FoodDetails(this.food, {this.dishes = const [], this.avoidedBy = 0});

  final AdminFood food;

  /// Names of the dishes it is an ingredient of.
  final List<String> dishes;

  /// How many users have it in their foods to avoid.
  final int avoidedBy;
}

/// What the list shows: search, filters and page.
@immutable
class FoodsQuery {
  const FoodsQuery({
    this.search = '',
    this.group,
    this.allergen,
    this.source,
    this.shown,
    this.common,
    this.pageSize = 10,
    this.page = 0,
  });

  /// The allergen filter's choice for foods without any tag.
  static const noTags = 'none';

  final String search;
  final String? group;

  /// An allergen code or [noTags].
  final String? allergen;

  /// The name of a [FoodSource].
  final String? source;

  /// True = only foods shown to users, false = only hidden ones.
  final bool? shown;

  /// True = only common foods, false = only the others.
  final bool? common;
  final int pageSize;

  /// 0 = the first page.
  final int page;

  bool get hasFilters =>
      search.trim().isNotEmpty ||
      group != null ||
      allergen != null ||
      source != null ||
      shown != null ||
      common != null;

  /// The same list on another page.
  FoodsQuery onPage(int page) => FoodsQuery(
    search: search,
    group: group,
    allergen: allergen,
    source: source,
    shown: shown,
    common: common,
    pageSize: pageSize,
    page: page,
  );

  /// A change of search, filter or page size: back to the first page.
  FoodsQuery change({
    String? search,
    int? pageSize,
    ValueGetter<String?>? group,
    ValueGetter<String?>? allergen,
    ValueGetter<String?>? source,
    ValueGetter<bool?>? shown,
    ValueGetter<bool?>? common,
  }) => FoodsQuery(
    search: search ?? this.search,
    group: group == null ? this.group : group(),
    allergen: allergen == null ? this.allergen : allergen(),
    source: source == null ? this.source : source(),
    shown: shown == null ? this.shown : shown(),
    common: common == null ? this.common : common(),
    pageSize: pageSize ?? this.pageSize,
  );
}

/// One page of the list, and how many foods match in all.
class FoodsPageData {
  const FoodsPageData(this.rows, this.total);
  final List<AdminFood> rows;
  final int total;
}

/// The Foods page's server calls. Every method throws an AuthFailure with
/// plain words when it fails.
abstract class AdminFoodsRepository {
  Future<FoodsPageData> list(FoodsQuery query);

  /// Null when the food no longer exists.
  Future<FoodDetails?> details(int id);

  Future<void> add(FoodInput food);

  /// Refused when someone else changed [old] after it was opened.
  Future<void> save(AdminFood old, FoodInput food);

  /// Refused while a dish uses the food.
  Future<void> delete(int id);
}

/// admin_app.dart gives the real one; tests give a pretend one.
final adminFoodsRepositoryProvider = Provider<AdminFoodsRepository>(
  (ref) => throw UnimplementedError('Set adminFoodsRepositoryProvider'),
);

/// The list's search, filters and page, kept while a food's page is open.
final foodsQueryProvider = NotifierProvider<FoodsQueryNotifier, FoodsQuery>(
  FoodsQueryNotifier.new,
);

class FoodsQueryNotifier extends Notifier<FoodsQuery> {
  @override
  FoodsQuery build() => const FoodsQuery();

  void set(FoodsQuery query) => state = query;
}
