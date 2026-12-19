import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/ph_date.dart';
import '../../auth/domain/auth_repository.dart';
import '../../onboarding/domain/onboarding_options.dart';
import '../../onboarding/domain/onboarding_repository.dart';
import '../../../core/utils/dumbbell_plates.dart';
import '../../onboarding/domain/sign_up_draft.dart';
import '../domain/profile_repository.dart';
import '../domain/user_profile.dart';

/// The real profile server calls (Supabase). The database's own rules
/// (RLS) make sure only the signed-in user's rows are read or changed.
class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client, this._onboarding);

  final SupabaseClient _client;

  /// For saving every answer at once (same as sign-up).
  final OnboardingRepository _onboarding;

  static const bucket = 'avatars';

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const AuthFailure(AuthMessages.somethingWrong);
    return id;
  }

  @override
  Future<UserProfile> load() => _run(() async {
    final uid = _uid;
    final p = await _client.from('profiles').select().eq('id', uid).single();
    final weights = await _client
        .from('body_weights')
        .select('weight_kg')
        .eq('user_id', uid)
        .order('recorded_on', ascending: false)
        .limit(1);
    final pains = await _client
        .from('user_pain_areas')
        .select('pain_area')
        .eq('user_id', uid);
    final allergies = await _client
        .from('user_allergies')
        .select('id, allergen, other_name')
        .eq('user_id', uid)
        .order('id', ascending: true);
    final avoided = await _client
        .from('user_avoided_foods')
        .select('user_allergy_id, foods(id, name, alt_name)')
        .eq('user_id', uid);

    final foodsByAllergy = <int, List<FoodChoice>>{};
    for (final a in avoided) {
      final f = a['foods'] as Map?;
      if (f == null) continue;
      foodsByAllergy
          .putIfAbsent((a['user_allergy_id'] as num).toInt(), () => [])
          .add(
            FoodChoice(
              id: (f['id'] as num).toInt(),
              name: f['name'] as String,
              altName: f['alt_name'] as String?,
            ),
          );
    }

    final birth = p['birthdate'] as String?;
    return UserProfile(
      id: uid,
      email: _client.auth.currentUser?.email ?? (p['email'] as String? ?? ''),
      firstName: p['first_name'] as String? ?? '',
      middleName: p['middle_name'] as String? ?? '',
      lastName: p['last_name'] as String? ?? '',
      contact: p['contact_number'] as String? ?? '',
      sex: p['sex'] as String?,
      birthdate: birth == null ? null : PhDate.fromDb(birth),
      heightCm: (p['height_cm'] as num?)?.toDouble(),
      weightKg: weights.isEmpty
          ? null
          : (weights.first['weight_kg'] as num).toDouble(),
      activityFactor: (p['activity_factor'] as num?)?.toDouble(),
      fitnessLevel: p['fitness_level'] as String?,
      equipment: p['equipment'] as String?,
      dumbbellKind: p['dumbbell_kind'] as String?,
      dumbbells: [
        for (final w in (p['dumbbell_weights_kg'] as List? ?? const []))
          (w as num).toDouble(),
      ]..sort(),
      plates: [
        for (final x in (p['dumbbell_plates'] as List? ?? const []))
          Plate.fromJson((x as Map).cast<String, Object?>()),
      ],
      daysPerWeek: (p['days_per_week'] as num?)?.toInt(),
      goal: p['goal'] as String?,
      painAreas: {for (final r in pains) r['pain_area'] as String},
      allergens: {
        for (final r in allergies)
          if (r['allergen'] != null) r['allergen'] as String,
      },
      otherAllergies: [
        for (final r in allergies)
          if (r['other_name'] != null)
            OtherAllergy(
              r['other_name'] as String,
              foodsByAllergy[(r['id'] as num).toInt()] ?? [],
            ),
      ],
      photoPath: p['photo_path'] as String?,
      onboardingCompleted: p['onboarding_completed'] == true,
    );
  });

  @override
  Future<DailyTarget?> todayTarget() => _run(() async {
    final rows = await _client.rpc<List<dynamic>>('ensure_daily_target');
    if (rows.isEmpty) return null;
    final r = rows.first as Map;
    return DailyTarget(
      calories: (r['calories'] as num).toDouble(),
      proteinG: (r['protein_g'] as num).toDouble(),
      fatG: (r['fat_g'] as num).toDouble(),
      carbsG: (r['carbs_g'] as num).toDouble(),
      goal: r['goal'] as String,
    );
  });

  @override
  Future<double> eatenOn(DateTime today) => _run(() async {
    final rows = await _client
        .from('food_logs')
        .select('energy_kcal')
        .eq('user_id', _uid)
        .eq('logged_date', PhDate.toDb(today));
    var total = 0.0;
    for (final r in rows) {
      total += (r['energy_kcal'] as num).toDouble();
    }
    return total;
  });

  Future<void> _update(Map<String, dynamic> values) =>
      _client.from('profiles').update(values).eq('id', _uid);

  @override
  Future<void> saveAccount({
    required String firstName,
    required String middleName,
    required String lastName,
    required String contact,
  }) => _run(
    () => _update({
      'first_name': firstName.trim(),
      'middle_name': middleName.trim().isEmpty ? null : middleName.trim(),
      'last_name': lastName.trim(),
      'contact_number': contact,
    }),
  );

  @override
  Future<void> saveBody({
    required String sex,
    required DateTime birthdate,
    required double heightCm,
    double? weightKg,
  }) => _run(() async {
    await _update({
      'sex': sex,
      'birthdate': PhDate.toDb(birthdate),
      'height_cm': heightCm,
    });
    if (weightKg != null) await _saveWeight(weightKg);
  });

  @override
  Future<void> saveActivity(double factor) =>
      _run(() => _update({'activity_factor': factor}));

  @override
  Future<void> saveFitness({
    required String level,
    required String equipment,
    required List<double> dumbbells,
    String? dumbbellKind,
    List<Plate> plates = const [],
    required int daysPerWeek,
  }) => _run(() {
    final has = equipment == Equipments.dumbbells;
    final adjustable = has && dumbbellKind == DumbbellKinds.adjustable;
    return _update({
      'fitness_level': level,
      'equipment': equipment,
      'dumbbell_kind': has
          ? (adjustable ? DumbbellKinds.adjustable : DumbbellKinds.fixed)
          : null,
      'dumbbell_weights_kg': has && !adjustable ? dumbbells : const <double>[],
      'dumbbell_plates': adjustable
          ? [for (final x in plates) x.toJson()]
          : const [],
      'days_per_week': daysPerWeek,
    });
  });

  @override
  Future<void> saveGoal(String goal) => _run(() => _update({'goal': goal}));

  @override
  Future<void> saveConditions(SignUpDraft d) => _run(
    () => _client.rpc<dynamic>(
      'save_conditions',
      params: {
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
    ),
  );

  @override
  Future<void> saveAllAnswers(SignUpDraft d) => _onboarding.saveAnswers(d);

  @override
  Future<void> logWeight(double kg) => _run(() => _saveWeight(kg));

  /// Today's weight. The database fills in today's Philippine date, so a
  /// wrong phone clock cannot save it on another day.
  Future<void> _saveWeight(double kg) => _client.from('body_weights').upsert({
    'user_id': _uid,
    'weight_kg': kg,
  }, onConflict: 'user_id,recorded_on');

  @override
  Future<String> uploadPhoto(Uint8List bytes, String extension) =>
      _run(() async {
        final uid = _uid;
        final ext = extension.toLowerCase() == 'jpeg'
            ? 'jpg'
            : extension.toLowerCase();
        final type = switch (ext) {
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => 'image/jpeg',
        };
        final old =
            (await _client
                    .from('profiles')
                    .select('photo_path')
                    .eq('id', uid)
                    .single())['photo_path']
                as String?;
        final path = '$uid/photo-${DateTime.now().millisecondsSinceEpoch}.$ext';
        final storage = _client.storage.from(bucket);
        await storage.uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: type),
        );
        try {
          await _update({'photo_path': path});
        } catch (_) {
          await storage.remove([path]);
          rethrow;
        }
        if (old != null && old != path) {
          try {
            await storage.remove([old]);
          } catch (_) {
            // The old file stays; account deletion removes the folder.
          }
        }
        return path;
      });

  @override
  Future<void> removePhoto() => _run(() async {
    final uid = _uid;
    final old =
        (await _client
                .from('profiles')
                .select('photo_path')
                .eq('id', uid)
                .single())['photo_path']
            as String?;
    await _update({'photo_path': null});
    if (old != null) {
      try {
        await _client.storage.from(bucket).remove([old]);
      } catch (_) {
        // The link is gone; account deletion removes the folder.
      }
    }
  });

  @override
  Future<Uint8List> downloadPhoto(String path) =>
      _run(() => _client.storage.from(bucket).download(path));

  Future<T> _run<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AuthFailure {
      rethrow;
    } on StorageException catch (e) {
      if ((e.statusCode ?? '') == '413' ||
          e.message.toLowerCase().contains('size')) {
        throw const AuthFailure(
          'That photo is too big. Pick a smaller one (up to 2 MB).',
        );
      }
      if (e.message.toLowerCase().contains('mime')) {
        throw const AuthFailure('Use a JPG, PNG or WEBP photo.');
      }
      throw const AuthFailure(AuthMessages.somethingWrong);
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
