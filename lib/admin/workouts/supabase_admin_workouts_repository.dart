import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../shell/admin_calls.dart';
import 'admin_workouts_repository.dart';

typedef _Row = Map<String, dynamic>;

/// The real server calls: database functions that answer only admins
/// (migrations 20261223090000_admin_workouts.sql and
/// 20261225090000_exercise_dataset.sql).
class SupabaseAdminWorkoutsRepository implements AdminWorkoutsRepository {
  SupabaseAdminWorkoutsRepository(this._client);

  final SupabaseClient _client;

  /// The private storage folder of the exercise pictures.
  static const pictures = 'exercise-media';

  static List<_Row> _rows(Object? list) => [
    for (final r in (list as List? ?? const [])) (r as Map).cast(),
  ];

  static int _int(Object? v) => (v as num).toInt();

  Future<PageOf<T>> _page<T>(
    String function,
    ListQuery q,
    _Row filters,
    T Function(_Row) make,
  ) => adminCall(() async {
    final rows = _rows(
      await _client.rpc<dynamic>(
        function,
        params: {
          'p_search': q.search,
          ...filters,
          'p_limit': q.pageSize,
          'p_offset': q.page * q.pageSize,
        },
      ),
    );
    return PageOf([
      for (final r in rows) make(r),
    ], rows.isEmpty ? 0 : _int(rows.first['total']));
  });

  // ---------- exercises ----------

  static AdminExercise _exercise(_Row r) => AdminExercise(
    id: _int(r['id']),
    name: r['name'] as String,
    equipment: r['equipment'] as String,
    dumbbells: (r['dumbbell_count'] as num?)?.toInt(),
    bodyPart: r['body_part'] as String?,
    target: r['target_muscle'] as String?,
    muscles: (r['muscle_groups'] as List).cast<String>(),
    routineCount: _int(r['routine_count']),
    ruleCount: _int(r['rule_count']),
    painAreas: (r['pain_areas'] as List).cast<String>(),
    addedBy: r['added_by_name'] as String?,
    version: r['updated_at'] as String,
  );

  static RoutineRef _ref(_Row r) => RoutineRef(
    id: _int(r['id']),
    level: r['fitness_level'] as String,
    equipment: r['equipment'] as String,
    number: _int(r['day_number']),
    title: r['title'] as String?,
  );

  static SafetyRule _rule(_Row r) {
    final action = SafetyAction.values.byName(r['action'] as String);
    return SafetyRule(
      r['pain_area'] as String,
      action,
      replacementId: (r['replacement_exercise_id'] as num?)?.toInt(),
      replacementName: r['replacement_name'] as String?,
      target: action == SafetyAction.replace ? Target.fromJson(r) : null,
    );
  }

  @override
  Future<PageOf<AdminExercise>> exercises(ListQuery q) =>
      _page('admin_list_exercises', q, {
        'p_equipment': q.filters['equipment'],
        'p_body_part': q.filters['body'],
        'p_muscle': q.filters['muscle'],
        'p_used': q.yes('used'),
        'p_safety': q.yes('safety'),
        'p_pain_area': q.yes('safety') == null ? q.filters['safety'] : null,
      }, _exercise);

  @override
  Future<ExerciseDetails?> exercise(int id) => adminCall(() async {
    final rows = _rows(
      await _client.rpc<dynamic>('admin_list_exercises', params: {'p_id': id}),
    );
    if (rows.isEmpty) return null;
    final d = (await _client.rpc<dynamic>(
      'admin_exercise_details',
      params: {'p_id': id},
    ) as Map).cast<String, dynamic>();
    return ExerciseDetails(
      _exercise(rows.first),
      routines: [for (final r in _rows(d['routines'])) _ref(r)],
      replacementFor: (d['replacement_for'] as List).cast<String>(),
      rules: [for (final r in _rows(d['rules'])) _rule(r)],
      otherMuscles: (d['secondary_muscles'] as List).cast<String>(),
      steps: (d['steps'] as List).cast<String>(),
      pictures: ExercisePictures(
        original: d['gif_path'] as String?,
        own: d['own_picture_path'] as String?,
        credit: d['picture_credit'] as String?,
        hidden: d['picture_hidden'] as bool? ?? false,
      ),
    );
  });

  @override
  Future<void> saveExercise(AdminExercise? old, ExerciseInput d) =>
      adminCall(() async {
        final p = d.picture;
        final file = p.file;
        final own = file == null ? p.own : await _upload(file);
        try {
          await _save(old, d, own);
        } on PostgrestException {
          // Refused: the new file is not needed. (After a lost connection it
          // may have been saved, so then the file stays.)
          if (file != null) await _removePicture(own);
          rethrow;
        }
        if (p.before != own) await _removePicture(p.before);
      }, explain: _saveProblem);

  /// Puts an own picture online under a new name, so nobody sees an old copy.
  Future<String> _upload(PictureFile f) async {
    final path =
        'own/${DateTime.now().microsecondsSinceEpoch}-'
        '${Random().nextInt(1 << 30)}.${f.type}';
    await _client.storage
        .from(pictures)
        .uploadBinary(
          path,
          f.bytes,
          fileOptions: FileOptions(
            contentType: 'image/${f.type == 'jpg' ? 'jpeg' : f.type}',
          ),
        );
    return path;
  }

  /// A file that cannot be deleted now only takes a little room.
  Future<void> _removePicture(String? path) async {
    if (path == null) return;
    try {
      await _client.storage.from(pictures).remove([path]);
    } catch (_) {}
  }

  Future<void> _save(AdminExercise? old, ExerciseInput d, String? own) =>
      _client.rpc<dynamic>(
        'admin_save_exercise',
        params: {
          'p_id': old?.id,
          'p_updated_at': old?.version,
          'p_name': d.name,
          'p_dumbbells': d.dumbbells,
          'p_rules': [
            for (final r in d.rules)
              {
                'pain_area': r.area,
                'action': r.action.name,
                'replacement_exercise_id': r.replacementId,
                ...?r.target?.toJson(),
              },
          ],
          'p_details': {
            'equipment': d.equipment,
            'body_part': d.bodyPart,
            'target_muscle': d.target,
            'secondary_muscles': d.otherMuscles,
            'steps': d.steps,
            'picture': {
              'own': own,
              'credit': own == null ? null : d.picture.credit,
              'hidden': own == null && d.picture.hidden,
            },
          },
        },
      );

  static String? _saveProblem(PostgrestException e) =>
      switch ((e.hint, e.code)) {
        ('changed', _) =>
          'Someone else changed this exercise while you had it open. '
              'Go back and open it again.',
        ('gone', _) => 'This exercise no longer exists.',
        ('replacement_gone', _) =>
          'A replacement you picked was deleted. Pick another one.',
        ('in_bodyweight', _) =>
          'A bodyweight routine uses this exercise, so it cannot need a '
              'dumbbell.',
        ('rule_dumbbell', _) =>
          'A bodyweight exercise cannot be replaced by a dumbbell exercise.',
        (_, '23505') => 'There is already an exercise with this name.',
        _ => null,
      };

  @override
  Future<void> deleteExercise(int id, {String? ownPicture}) => adminCall(
    () async {
      await _client.rpc<dynamic>('admin_delete_exercise', params: {'p_id': id});
      await _removePicture(ownPicture);
    },
    explain: (e) => switch (e.hint) {
      'gone' => 'This exercise no longer exists.',
      'in_use' =>
        'A routine or a safety filter uses this exercise now. '
            'Take it out there first.',
      _ => null,
    },
  );

  @override
  Future<Uint8List> picture(String path) =>
      adminCall(() => _client.storage.from(pictures).download(path));

  // ---------- routines ----------

  static AdminRoutine _routine(_Row r) => AdminRoutine(
    id: _int(r['id']),
    level: r['fitness_level'] as String,
    equipment: r['equipment'] as String,
    number: _int(r['day_number']),
    title: r['title'] as String?,
    restSeconds: _int(r['rest_seconds']),
    exerciseCount: _int(r['exercise_count']),
    setCount: _int(r['set_count']),
    shown: r['shown'] == true,
    addedBy: r['added_by_name'] as String?,
    version: r['updated_at'] as String,
  );

  @override
  Future<PageOf<AdminRoutine>> routines(ListQuery q) =>
      _page('admin_list_routines', q, {
        'p_level': q.filters['level'],
        'p_equipment': q.filters['equipment'],
        'p_shown': q.yes('shown'),
      }, _routine);

  @override
  Future<RoutineDetails?> routine(int id) => adminCall(() async {
    final rows = _rows(
      await _client.rpc<dynamic>('admin_list_routines', params: {'p_id': id}),
    );
    if (rows.isEmpty) return null;
    final lines = await _client
        .from('routine_exercises')
        .select(
          'exercise_id, muscle_group, sets, target_min, target_max, unit, '
          'per_side, exercises(name, equipment, dumbbell_count)',
        )
        .eq('routine_id', id)
        .order('position', ascending: true);
    return RoutineDetails(_routine(rows.first), [
      for (final l in lines)
        RoutineItem(
          exerciseId: _int(l['exercise_id']),
          name: l['exercises']['name'] as String,
          equipment: l['exercises']['equipment'] as String,
          dumbbells: (l['exercises']['dumbbell_count'] as num?)?.toInt(),
          muscle: l['muscle_group'] as String,
          sets: _int(l['sets']),
          target: Target.fromJson(l),
        ),
    ]);
  });

  @override
  Future<List<PlanDay>> days(String level, String equipment) => adminCall(
    () async {
      final rows = await _client
          .from('workout_schedule')
          .select(
            'days_per_week, weekday, '
            'routines(id, fitness_level, equipment, day_number, title)',
          )
          .eq('fitness_level', level)
          .eq('equipment', equipment)
          .order('days_per_week', ascending: true)
          .order('weekday', ascending: true);
      return [
        for (final r in rows)
          PlanDay(
            _int(r['days_per_week']),
            _int(r['weekday']),
            r['routines'] == null ? null : _ref((r['routines'] as Map).cast()),
          ),
      ];
    },
  );

  @override
  Future<void> saveRoutine(AdminRoutine? old, RoutineInput d) => adminCall(
    () => _client.rpc<dynamic>(
      'admin_save_routine',
      params: {
        'p_id': old?.id,
        'p_updated_at': old?.version,
        'p_title': d.title,
        'p_level': d.level,
        'p_equipment': d.equipment,
        'p_rest_seconds': d.restSeconds,
        'p_lines': [
          for (final i in d.items)
            {
              'exercise_id': i.exerciseId,
              'muscle_group': i.muscle,
              'sets': i.sets,
              ...i.target.toJson(),
            },
        ],
        'p_days': [
          for (final x in d.days)
            {'days_per_week': x.plan, 'day': x.day, 'was': x.routine?.id},
        ],
      },
    ),
    explain: (e) => switch (e.hint) {
      'changed' =>
        'Someone else changed this routine or its days while you had it '
            'open. Go back and open it again.',
      'days_changed' =>
        'Someone else changed the days while you had this open. '
            'Go back and open it again.',
      'gone' => 'This routine no longer exists.',
      'exercise_gone' =>
        'An exercise in this routine was deleted. Take it out.',
      'dumbbell' => 'A bodyweight routine cannot have a dumbbell exercise.',
      'has_days' =>
        'Users have this routine. Give its days to another routine first.',
      'days' => '${e.message}. Check the days.',
      _ => null,
    },
  );

  @override
  Future<void> deleteRoutine(int id) => adminCall(
    () => _client.rpc<dynamic>('admin_delete_routine', params: {'p_id': id}),
    explain: (e) => switch (e.hint) {
      'gone' => 'This routine no longer exists.',
      'has_days' =>
        'Users have this routine. Give its days to another routine first.',
      _ => null,
    },
  );
}
