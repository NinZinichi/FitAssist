import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens;
import '../shell/admin_calls.dart';
import 'admin_dishes_repository.dart';

/// The real server calls: database functions that answer only admins
/// (migration 20261222120000_admin_dishes.sql).
class SupabaseAdminDishesRepository implements AdminDishesRepository {
  SupabaseAdminDishesRepository(this._client);

  final SupabaseClient _client;

  static const gone = 'This dish no longer exists.';
  static const foodGone =
      'A food in this dish was deleted from the food list. '
      'Take it out of the dish.';

  Future<List<Map<String, dynamic>>> _rows(
    String function,
    Map<String, dynamic> params,
  ) async {
    final rows = await _client.rpc<List<dynamic>>(function, params: params);
    return [for (final r in rows) (r as Map).cast<String, dynamic>()];
  }

  static double _num(Object? v) => (v as num).toDouble();
  static double? _opt(Object? v) => (v as num?)?.toDouble();

  static FoodAllergens _allergens(Map<String, dynamic> r) => FoodAllergens(
    contains: (r['contains_allergens'] as List).cast<String>(),
    mayContain: (r['may_contain_allergens'] as List).cast<String>(),
  );

  static DishServing _serving(Map<String, dynamic> r) => DishServing(
    grams: _num(r['serving_grams']),
    kcal: _num(r['energy_kcal']),
    protein: _num(r['protein_g']),
    carbs: _num(r['carbs_g']),
    fat: _num(r['fat_g']),
    allergens: _allergens(r),
  );

  static AdminDish _dish(Map<String, dynamic> r) => AdminDish(
    id: (r['id'] as num).toInt(),
    name: r['name'] as String,
    altName: r['alt_name'] as String?,
    version: r['updated_at'] as String,
    addedBy: r['added_by_name'] as String?,
    serving: r['serving_grams'] == null ? null : _serving(r),
  );

  static DishLine _line(Map<String, dynamic> r) => DishLine(
    Ingredient(
      foodId: (r['food_id'] as num?)?.toInt(),
      name: r['name'] as String,
      altName: r['alt_name'] as String?,
      kcal: _num(r['energy_kcal']),
      protein: _num(r['protein_g']),
      carbs: _num(r['carbs_g']),
      fat: _num(r['fat_g']),
      fiber: _opt(r['fiber_g']),
      sugars: _opt(r['sugars_g']),
      sodium: _opt(r['sodium_mg']),
      allergens: _allergens(r),
    ),
    _num(r['grams']),
  );

  /// A line as the database table's columns. A food from the list sends only
  /// its id: its values always come from the food list.
  static Map<String, dynamic> _json(DishLine l) {
    final i = l.ingredient;
    return {
      'grams': l.grams,
      if (!i.isOwn)
        'food_id': i.foodId
      else ...{
        'own_name': i.name,
        'own_kcal': i.kcal,
        'own_protein_g': i.protein,
        'own_fat_g': i.fat,
        'own_carbs_g': i.carbs,
        'own_fiber_g': i.fiber,
        'own_sugars_g': i.sugars,
        'own_sodium_mg': i.sodium,
        'own_contains': i.allergens.contains,
        'own_may_contain': i.allergens.mayContain,
      },
    };
  }

  @override
  Future<DishesPageData> list(DishesQuery q) => adminCall(() async {
    final rows = await _rows('admin_list_dishes', {
      'p_search': q.search,
      'p_allergen': q.allergen,
      'p_limit': q.pageSize,
      'p_offset': q.page * q.pageSize,
    });
    return DishesPageData([
      for (final r in rows) _dish(r),
    ], rows.isEmpty ? 0 : (rows.first['total'] as num).toInt());
  });

  @override
  Future<DishDetails?> details(int id) => adminCall(() async {
    final rows = await _rows('admin_list_dishes', {'p_id': id});
    if (rows.isEmpty) return null;
    final lines = await _rows('admin_dish_lines', {'p_id': id});
    return DishDetails(_dish(rows.first), [for (final l in lines) _line(l)]);
  });

  @override
  Future<DishServing> preview(List<DishLine> lines) => adminCall(
    () async => _serving(
      (await _rows('admin_dish_preview', {
        'p_lines': [for (final l in lines) _json(l)],
      })).first,
    ),
    explain: (e) => e.hint == 'food_gone' ? foodGone : null,
  );

  @override
  Future<void> add(DishInput dish) => _save(null, dish);

  @override
  Future<void> save(AdminDish old, DishInput dish) => _save(old, dish);

  Future<void> _save(AdminDish? old, DishInput d) => adminCall(
    () => _client.rpc<dynamic>(
      'admin_save_dish',
      params: {
        'p_id': old?.id,
        'p_updated_at': old?.version,
        'p_name': d.name,
        'p_alt_name': d.altName,
        'p_lines': [for (final l in d.lines) _json(l)],
      },
    ),
    explain: (e) => switch ((e.hint, e.code)) {
      ('changed', _) =>
        'Someone else changed this dish while you had it open. '
            'Go back and open it again.',
      ('gone', _) => gone,
      ('ingredients', _) => 'A dish needs 1 to 50 ingredients.',
      (_, '23503') => foodGone,
      (_, '23505') => 'There is already a dish with this English name.',
      _ => null,
    },
  );

  @override
  Future<void> delete(int id) => adminCall(
    () => _client.rpc<dynamic>('admin_delete_dish', params: {'p_id': id}),
    explain: (e) => e.hint == 'gone' ? gone : null,
  );
}
