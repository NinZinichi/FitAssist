import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens, Portion;
import '../shell/admin_calls.dart';
import 'admin_foods_repository.dart';

/// The real server calls: database functions that answer only admins
/// (migrations 20261222090000_admin_foods.sql,
/// 20261222100000_food_added_by.sql and
/// 20261230100000_everyday_foods.sql).
class SupabaseAdminFoodsRepository implements AdminFoodsRepository {
  SupabaseAdminFoodsRepository(this._client);

  final SupabaseClient _client;

  static const gone = 'This food no longer exists.';

  Future<List<Map<String, dynamic>>> _rows(
    String function,
    Map<String, dynamic> params,
  ) async {
    final rows = await _client.rpc<List<dynamic>>(function, params: params);
    return [for (final r in rows) (r as Map).cast<String, dynamic>()];
  }

  static double? _opt(Object? v) => (v as num?)?.toDouble();

  static AdminFood _food(Map<String, dynamic> r) => AdminFood(
    id: (r['id'] as num).toInt(),
    fctId: r['fct_id'] as String?,
    edited: r['fnri_edited'] == true,
    addedBy: r['added_by_name'] as String?,
    cupGrams: _opt(r['cup_grams']),
    version: r['updated_at'] as String,
    values: FoodInput(
      name: r['name'] as String,
      altName: r['alt_name'] as String?,
      group: r['food_group'] as String,
      ediblePct: _opt(r['edible_portion_pct']),
      kcal: (r['energy_kcal'] as num).toDouble(),
      protein: (r['protein_g'] as num).toDouble(),
      carbs: (r['carbs_g'] as num).toDouble(),
      fat: (r['fat_g'] as num).toDouble(),
      fiber: _opt(r['fiber_g']),
      sugars: _opt(r['sugars_g']),
      sodium: _opt(r['sodium_mg']),
      allergens: FoodAllergens(
        contains: (r['contains_allergens'] as List).cast<String>(),
        mayContain: (r['may_contain_allergens'] as List).cast<String>(),
      ),
      portionGrams: _opt(r['portion_grams']),
      portionName: r['portion_name'] as String?,
      showToUsers: r['show_to_users'] != false,
      everydayName: r['everyday_name'] as String?,
      everydayNameEn: r['everyday_name_en'] as String?,
      searchWords: r['search_words'] as String?,
      common: r['is_common'] == true,
      morePortions: Portion.listFrom(r['more_portions']),
    ),
  );

  @override
  Future<FoodsPageData> list(FoodsQuery q) => adminCall(() async {
    final rows = await _rows('admin_list_foods', {
      'p_search': q.search,
      'p_group': q.group,
      'p_allergen': q.allergen,
      'p_source': q.source,
      'p_shown': q.shown,
      'p_common': q.common,
      'p_limit': q.pageSize,
      'p_offset': q.page * q.pageSize,
    });
    return FoodsPageData([
      for (final r in rows) _food(r),
    ], rows.isEmpty ? 0 : (rows.first['total'] as num).toInt());
  });

  @override
  Future<FoodDetails?> details(int id) => adminCall(() async {
    final rows = await _rows('admin_list_foods', {'p_id': id});
    if (rows.isEmpty) return null;
    final uses = await _rows('admin_food_uses', {'p_id': id});
    return FoodDetails(
      _food(rows.first),
      dishes: (uses.first['dishes'] as List).cast<String>(),
      avoidedBy: (uses.first['avoided_by'] as num).toInt(),
    );
  });

  @override
  Future<void> add(FoodInput food) => _save(null, food);

  @override
  Future<void> save(AdminFood old, FoodInput food) => _save(old, food);

  Future<void> _save(AdminFood? old, FoodInput f) => adminCall(
    () => _client.rpc<dynamic>(
      'admin_save_food',
      params: {
        'p_id': old?.id,
        'p_updated_at': old?.version,
        'p_food': {
          'name': f.name,
          'alt_name': f.altName,
          'food_group': f.group,
          'edible_portion_pct': f.ediblePct,
          'energy_kcal': f.kcal,
          'protein_g': f.protein,
          'fat_g': f.fat,
          'carbs_g': f.carbs,
          'fiber_g': f.fiber,
          'sugars_g': f.sugars,
          'sodium_mg': f.sodium,
          'portion_grams': f.portionGrams,
          'portion_name': f.portionName,
          'show_to_users': f.showToUsers,
          'everyday_name': f.everydayName,
          'everyday_name_en': f.everydayNameEn,
          'search_words': f.searchWords,
          'is_common': f.common,
          'more_portions': [
            for (final p in f.morePortions) {'name': p.name, 'grams': p.grams},
          ],
        },
        'p_contains': f.allergens.contains,
        'p_may_contain': f.allergens.mayContain,
      },
    ),
    explain: (e) => switch ((e.hint, e.code)) {
      ('changed', _) =>
        'Someone else changed this food while you had it open. '
            'Go back and open it again.',
      ('gone', _) => gone,
      ('cup_portion', _) =>
        'This food can be logged in cups, so enter the grams in 1 cup.',
      (_, '23505') =>
        'There is already a food with this name and Filipino name.',
      _ => null,
    },
  );

  @override
  Future<void> delete(int id) => adminCall(
    () => _client.rpc<dynamic>('admin_delete_food', params: {'p_id': id}),
    explain: (e) => switch ((e.hint, e.code)) {
      ('gone', _) => gone,
      (_, '23503') => 'A dish uses this food. Take it out of the dish first.',
      _ => null,
    },
  );
}
