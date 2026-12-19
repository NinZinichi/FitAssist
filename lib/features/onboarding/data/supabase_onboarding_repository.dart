import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/ph_date.dart';
import '../../auth/domain/auth_repository.dart';
import '../domain/onboarding_options.dart';
import '../domain/onboarding_repository.dart';
import '../domain/sign_up_draft.dart';

/// The real onboarding server calls (Supabase).
class SupabaseOnboardingRepository implements OnboardingRepository {
  SupabaseOnboardingRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<void> saveAnswers(SignUpDraft d) => _run(() async {
    final hasDumbbells = d.equipment == Equipments.dumbbells;
    final adjustable =
        hasDumbbells && d.dumbbellKind == DumbbellKinds.adjustable;
    final dumbbells = hasDumbbells && !adjustable
        ? d.dumbbells
        : const <double>[];
    await _client.rpc<dynamic>(
      'save_onboarding',
      params: {
        'p_sex': d.sex,
        'p_birthdate': d.birthdate == null ? null : PhDate.toDb(d.birthdate!),
        'p_height_cm': d.heightCm,
        'p_weight_kg': d.weightKg,
        'p_activity_factor': d.activityFactor,
        'p_fitness_level': d.fitnessLevel,
        'p_equipment': d.equipment,
        'p_dumbbell_weights_kg': dumbbells,
        'p_dumbbell_kind': hasDumbbells
            ? (adjustable ? DumbbellKinds.adjustable : DumbbellKinds.fixed)
            : null,
        'p_dumbbell_plates': adjustable
            ? [for (final p in d.plates) p.toJson()]
            : const [],
        'p_days_per_week': d.daysPerWeek,
        'p_goal': d.goal,
        'p_pain_areas': d.noPain ? const <String>[] : d.painAreas.toList(),
        'p_allergens': d.noAllergies ? const <String>[] : d.allergens.toList(),
        'p_other_allergies': d.noAllergies
            ? const []
            : [
                for (final o in d.otherAllergies)
                  {
                    'name': o.name,
                    'food_ids': [for (final f in o.foods) f.id],
                  },
              ],
      },
    );
  });

  @override
  Future<List<FoodChoice>> searchFoods(String query) => _run(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'search_foods_public',
      params: {'p_query': query.trim()},
    );
    return [
      for (final r in rows)
        FoodChoice(
          id: ((r as Map)['id'] as num).toInt(),
          name: r['name'] as String,
          altName: r['alt_name'] as String?,
        ),
    ];
  });

  Future<T> _run<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AuthFailure {
      rethrow;
    } catch (e) {
      final text = e.toString().toLowerCase();
      if (text.contains('socket') ||
          text.contains('clientexception') ||
          text.contains('failed host lookup')) {
        throw const AuthFailure(AuthMessages.noInternet);
      }
      throw const AuthFailure(AuthMessages.somethingWrong);
    }
  }
}

/// Sign-up answers in the phone's locked storage (flutter_secure_storage,
/// the same safe place as the PIN). Removed once saved to the account.
class SecureDraftStore implements DraftStore {
  SecureDraftStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const key = 'signup_draft';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: key);

  @override
  Future<void> write(String json) => _storage.write(key: key, value: json);

  @override
  Future<void> delete() => _storage.delete(key: key);
}
