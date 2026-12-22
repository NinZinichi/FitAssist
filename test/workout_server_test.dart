import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fitassist/features/workout/data/supabase_workout_repository.dart';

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
            'pain_areas': ['Knee', 'Hip'],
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
    expect(
      r.leftOut.single.note,
      'Left out for your knee and hip pain: TEST Lunge',
    );
  });

  test('The started routine as the database sends it', () async {
    final lines = await repo([line]).startWorkout(5);
    expect(lines.single.name, 'TEST Bridge');
  });
}
