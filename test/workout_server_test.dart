import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fitassist/features/workout/data/supabase_workout_repository.dart';
import 'package:fitassist/features/workout/domain/exercise_info.dart';

/// The database's answers, in the shape my_program() and start_workout()
/// really give them (migration 20261223090000_admin_workouts.sql).
void main() {
  const line = {
    'id': 48,
    'name': 'TEST Bridge',
    'sets': 3,
    'unit': 'reps',
    'per_side': null,
    'position': 1,
    'replaces': 'TEST Squat',
    'pain_areas': ['Knee'],
    'target_max': 12,
    'target_min': 10,
    'exercise_id': 34,
    'muscle_group': 'Legs',
    'uses_dumbbell': true,
    'dumbbell_count': 1,
  };
  const program = {
    'routines': [
      {
        'id': 5,
        'title': 'TEST day',
        'left_out': [
          {
            'name': 'TEST Lunge',
            'pain_areas': ['Knee', 'Back'],
          },
        ],
        'equipment': 'dumbbells',
        'day_number': 1,
        'rest_seconds': 45,
        'fitness_level': 'intermediate',
        'lines': [line],
      },
    ],
    'schedule': [
      {'weekday': 1, 'day_number': 1},
      {'weekday': 2, 'day_number': null},
    ],
    'equipment': 'dumbbells',
    'program_day': 1,
    'days_per_week': 3,
    'dumbbell_kind': 'adjustable',
    'fitness_level': 'intermediate',
    'dumbbell_plates': [
      {'kg': 1.25, 'count': 4},
    ],
    'program_day_from': '2026-12-21',
    'dumbbell_weights_kg': <num>[],
    'onboarding_completed': true,
  };

  SupabaseWorkoutRepository repo(Object answer) => SupabaseWorkoutRepository(
    SupabaseClient(
      'http://localhost',
      'key',
      httpClient: MockClient(
        (r) async => http.Response(
          jsonEncode(answer),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: r,
        ),
      ),
    ),
  );

  test('The program as the database sends it', () async {
    final p = await repo(program).loadProgram();
    expect(p.schedule, {1: 1, 2: null});
    expect(p.plates.single.kg, 1.25);
    final r = p.routines.single;
    expect((r.level, r.restSeconds), ('intermediate', 45));
    expect(r.lines.single.changedNote, 'Changed for your knee pain');
    // Removed by the safety filter: not in the list, and no note.
    expect(r.lines.map((l) => l.name), ['TEST Bridge']);
  });

  test('Which picture and credit an exercise shows', () async {
    Map<String, Object?> row(int id, {String? own, String? by, bool? hidden}) =>
        {
          'id': id,
          'own_picture_path': own,
          'picture_credit': by,
          'picture_hidden': hidden ?? false,
          'gif_path': 'gif/1.gif',
          'image_path': 'images/1.jpg',
          'instruction_steps': ['Stand.', 'Bend.'],
          'target_muscle': 'glutes',
          'secondary_muscles': ['hamstrings'],
        };
    final x = await repo([
      row(1),
      row(2, own: 'own/2.png', by: 'TEST Maker'),
      row(3, own: 'own/3.png'),
      row(4, hidden: true),
      {...row(5), 'gif_path': null, 'instruction_steps': <String>[]},
    ]).exerciseInfo([1, 2, 3, 4, 5]);
    expect((x[1]!.picture, x[1]!.credit), ('gif/1.gif', pictureCredit));
    expect(
      (x[2]!.picture, x[2]!.credit),
      ('own/2.png', 'Picture by TEST Maker'),
    );
    expect((x[3]!.picture, x[3]!.credit), ('own/3.png', null));
    expect((x[4]!.picture, x[4]!.credit), (null, null));
    expect(
      [for (final i in x.values) i.thumbnail],
      ['images/1.jpg', 'own/2.png', 'own/3.png', null, 'images/1.jpg'],
    );
    expect(
      [for (final i in x.values) i.hasHowTo],
      [
        true, true, true, true, false, //
      ],
    );
    final again = ExerciseInfo.fromJson(x[2]!.toJson());
    expect(again.toJson(), x[2]!.toJson());
    expect(again.steps, ['Stand.', 'Bend.']);
  });

  test('The library: more than the 1,000 rows of one answer', () async {
    final asked = <String>[];
    final r = SupabaseWorkoutRepository(
      SupabaseClient(
        'http://localhost',
        'key',
        httpClient: MockClient((q) async {
          final from = int.parse(q.url.queryParameters['offset'] ?? '0');
          asked.add('$from');
          return http.Response(
            jsonEncode([
              for (var i = from; i < 1338 && i < from + 1000; i++)
                {
                  'id': i,
                  'name': 'TEST $i',
                  'body_part': 'upper arms',
                  'target_muscle': 'biceps',
                  'equipment': 'cable',
                  'image_path': 'images/$i.jpg',
                  'own_picture_path': i == 1 ? 'own/1.png' : null,
                  'picture_hidden': i == 2,
                },
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: q,
          );
        }),
      ),
    );
    final all = await r.libraryExercises();
    expect(asked, ['0', '1000']);
    expect({for (final e in all) e.id}, hasLength(1338));
    expect(
      [for (final e in all.take(3)) e.thumbnail],
      ['images/0.jpg', 'own/1.png', null],
    );
    expect(all.first.about, 'Biceps • Cable');
  });

  test('The started routine as the database sends it', () async {
    final lines = await repo([line]).startWorkout(5);
    expect(lines.single.name, 'TEST Bridge');
  });
}
