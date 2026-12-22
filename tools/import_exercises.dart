// Turns the exercise dataset (1,324 exercises, data/exercises.json) into a SQL file. English only.
//
// Usage (from the project folder):
//   dart run tools/import_exercises.dart <dataset folder> [output.sql]
// Default output: supabase/seed/exercises.sql
//
// Load it after supabase/seed/workouts.sql with:
//   supabase db query --remote --yes -f supabase/seed/exercises.sql
// and put the pictures online with (from inside the dataset folder):
//   supabase storage cp -r images ss:///exercise-media/images   (the same for videos)
//
// Decisions (Allen, 2026-12-22):
//   - 40 of the coach's 54 exercises are in the dataset: the same row gets the dataset's name and details, so
//     routines and old workouts keep working. The other 14 stay as they are.
//   - "(male)" stays in a name, "(female)" is taken out; a name used twice gets "v. 2".
//   - 6 exercises have steps that do not match their picture or name: their steps stay empty.
//   - 1 or 2 dumbbells: the coach's 19 keep their approved number; the others by the steps, checked against the
//     pictures (the picture decides).

import 'dart:convert';
import 'dart:io';

/// Dataset number → the coach's name.
const ours = {
  '3119': 'Bodyweight Squat',
  '3013': 'Glute Bridge',
  '1373': 'Standing Calf Raise',
  '0659': 'Wall Push-up',
  '3211': 'Knee Push-up',
  '2398': 'Close-Grip Knee Push-up',
  '0872': 'Reverse Crunch',
  '0003': 'Bicycle Crunch',
  '3645': 'Single-Leg Glute Bridge',
  '1387': 'Single-Leg Calf Raise',
  '3699': 'Plank Shoulder Taps',
  '1326': 'Chin-up',
  '0662': 'Standard Push-up',
  '1311': 'Wide Push-up',
  '0493': 'Incline Push-up',
  '0283': 'Diamond Push-up',
  '0259': 'Close-Grip Push-up',
  '0514': 'Jump Squat',
  '0865': 'Leg Raises',
  '0279': 'Decline Push-up',
  '1771': 'Bodyweight Triceps Extension',
  '1760': 'Dumbbell Goblet Squat',
  '0381': 'Dumbbell Reverse Lunge',
  '1459': 'Dumbbell Romanian Deadlift',
  '0293': 'Dumbbell Bent-Over Row',
  '0383': 'Dumbbell Reverse Fly',
  '0426': 'Dumbbell Shoulder Press',
  '0294': 'Dumbbell Biceps Curl',
  '0430': 'Dumbbell Overhead Triceps Extension',
  '2808': 'Dumbbell Sumo Squat',
  '0417': 'Dumbbell Standing Calf Raise',
  '0334': 'Dumbbell Lateral Raise',
  '0313': 'Dumbbell Hammer Curl',
  '0292': 'Single-Arm Dumbbell Row',
  '0410': 'Dumbbell Bulgarian Split Squat',
  '0409': 'Dumbbell Single-Leg Calf Raise',
  '0832': 'Weighted Crunch',
  '0375': 'Dumbbell Pullover',
  '0297': 'Concentration Curl',
  '0333': 'Dumbbell Triceps Kickback',
};

/// The second one of two with the same name.
const second = {'1371', '1628', '0576', '0656', '1766', '1394', '2801', '2800'};

/// Steps that do not match the picture or the name.
const noSteps = {'3211', '1771', '0430', '0656', '0697', '1766'};

/// Number of dumbbells by the picture, where the steps are unclear or say something else.
const byPicture = {
  1: {
    // unclear in the steps
    '0339', '1291', '1414', '1671', '1330', '0400', '1380', '1738', //
    // the steps say 2
    '3635',
    '2470',
    '0347',
    '0349',
    '2705',
    '2706',
    '0371',
    '0377',
    '0309',
    '0864',
    '5201',
    '2803',
    '0660', //
    '1733',
  },
  2: {
    // unclear in the steps
    '1274',
    '2403',
    '1647',
    '1648',
    '0286',
    '1649',
    '1650',
    '0291',
    '1729',
    '0387',
    '1676',
    '0388',
    '1379', //
    '3546', '3560', '0414', '0415', '2189', //
    // the steps say 1
    '1437',
    '0337',
    '0373',
    '1673',
    '0402',
    '1746',
    '0777',
    '0288',
    '1742',
    '1757',
  },
};

final problems = <String>[];

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      'Usage: dart run tools/import_exercises.dart <dataset folder> [output.sql]',
    );
    exit(64);
  }
  final folder = args[0];
  final outPath = args.length > 1 ? args[1] : 'supabase/seed/exercises.sql';
  final all = [
    for (final x in jsonDecode(
      File('$folder/data/exercises.json').readAsStringSync(),
    ) as List)
      (x as Map).cast<String, dynamic>(),
  ];

  final updates = <String>[];
  final inserts = <String>[];
  final names = <String, String>{};
  for (final x in all) {
    final id = x['id'] as String;
    final name =
        title(x['name'] as String) + (second.contains(id) ? ' v. 2' : '');
    final twin = names[name.toLowerCase()];
    if (twin != null) problems.add('$id and $twin have the same name: $name');
    names[name.toLowerCase()] = id;
    if (name.length > 80) problems.add('$id: the name is too long');

    // Weighted Crunch is one of the coach's dumbbell exercises.
    final equipment = switch (x['equipment'] as String) {
      _ when id == '0832' => 'dumbbell',
      'body weight' => 'bodyweight',
      final e => e,
    };
    final steps = noSteps.contains(id)
        ? const <String>[]
        : list((x['instruction_steps'] as Map)['en']);
    if (steps.isEmpty && !noSteps.contains(id)) {
      problems.add('$id: no English steps');
    }
    for (final f in [x['image'], x['gif_url']]) {
      if (!File('$folder/$f').existsSync()) problems.add('$id: no file $f');
    }

    final old = ours[id];
    final details = {
      'dataset_id': sql(id),
      'name': sql(name),
      'equipment': sql(equipment),
      'body_part': sql(x['body_part'] as String),
      'target_muscle': sql(x['target'] as String),
      'secondary_muscles': array(list(x['secondary_muscles'])),
      'instruction_steps': array(steps),
      'image_path': sql(x['image'] as String),
      'gif_path': sql(x['gif_url'] as String),
    };
    if (old != null) {
      updates.add(
        'update public.exercises set ${details.entries.map((e) => '${e.key} = ${e.value}').join(', ')}\n'
        '  where name = ${sql(old)} and dataset_id is null\n'
        '  and not exists (select 1 from public.exercises where dataset_id = ${sql(id)});',
      );
    } else {
      final count = equipment == 'dumbbell'
          ? dumbbells(id, x['instructions']['en'] as String)
          : null;
      inserts.add(
        '  (${details.values.join(', ')}, ${count != null}, ${count ?? 'null'}, true)',
      );
    }
  }
  for (final id in ours.keys) {
    if (!all.any((x) => x['id'] == id)) {
      problems.add('$id (${ours[id]}) is not in the dataset');
    }
  }

  if (problems.isNotEmpty) {
    stderr.writeln('Stopped. Nothing written. Problems found:');
    for (final p in problems) {
      stderr.writeln('  - $p');
    }
    exit(1);
  }

  final license = File('$folder/LICENSE')
      .readAsLinesSync()
      .takeWhile((l) => !l.startsWith('-----'));
  final out = StringBuffer()
    ..writeln(
      '-- Exercise dataset: ${updates.length} of the coach\'s exercises overwritten, ${inserts.length} new ones.',
    )
    ..writeln(
      '-- Made by tools/import_exercises.dart. Do not edit by hand; run the script again instead.',
    )
    ..writeln(
      '-- Loading it again changes nothing that is there (admins\' edits stay), but brings back dataset exercises',
    )
    ..writeln('-- that an admin deleted.')
    ..writeln(
      '-- Pictures and GIFs: © Gym visual, https://gymvisual.com/ (not covered by the license below).',
    )
    ..writeln('--');
  for (final l in license) {
    out.writeln('-- $l'.trimRight());
  }
  out
    ..writeln('begin;')
    ..writeln(updates.join('\n'))
    ..writeln(
      'insert into public.exercises (dataset_id, name, equipment, body_part, target_muscle, secondary_muscles,',
    )
    ..writeln(
      '  instruction_steps, image_path, gif_path, uses_dumbbell, dumbbell_count, starting_one) values',
    )
    ..writeln(inserts.join(',\n'))
    ..writeln('on conflict (dataset_id) do nothing;')
    ..writeln('commit;');
  File(outPath)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(out.toString());
  stdout.writeln(
    'Wrote ${updates.length} overwrites and ${inserts.length} new exercises to $outPath',
  );
}

/// "push-up (wall) v. 2" → "Push-up (Wall) v. 2".
String title(String name) => name
    .replaceAll('в°', '°')
    .replaceAll('_', ' ')
    .replaceAll(RegExp(r'\s*\(?\bfemale\b\)?'), '')
    .trim()
    .split(RegExp(r'\s+'))
    .map((w) {
      if (w == 'v.') return w;
      if (const {
        'ez',
        'pov',
        'ii',
        'iii',
      }.contains(w.replaceAll(RegExp(r'[()]'), ''))) {
        return w.toUpperCase();
      }
      final i = w.startsWith('(') ? 1 : 0;
      return w.length <= i
          ? w
          : w.substring(0, i) + w[i].toUpperCase() + w.substring(i + 1);
    })
    .join(' ');

/// 1 or 2 for a dumbbell exercise.
int? dumbbells(String id, String text) {
  for (final MapEntry(key: count, value: ids) in byPicture.entries) {
    if (ids.contains(id)) return count;
  }
  final t = text.toLowerCase();
  final two = t.contains(RegExp('dumbbells|each hand'));
  final one = t.contains(
    RegExp(
      'dumbbell in one hand|dumbbell with both hands|one dumbbell|a dumbbell vertically|dumbbell in your',
    ),
  );
  if (two == one) problems.add('$id: 1 or 2 dumbbells? Look at its picture');
  return two ? 2 : 1;
}

List<String> list(Object? v) => [
  for (final s in v as List? ?? const [])
    if ((s as String).trim().isNotEmpty) s.trim(),
];

String array(List<String> v) =>
    v.isEmpty ? "'{}'" : 'array[${v.map(sql).join(', ')}]';

/// A text value for SQL, with single quotes doubled.
String sql(String s) => "'${s.replaceAll("'", "''")}'";
