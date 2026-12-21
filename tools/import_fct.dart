// Turns the FNRI Philippine Food Composition Table JSON files into a SQL file.
//
// Usage (from the project folder):
//   dart run tools/import_fct.dart <folder with the FCT .json files> [output.sql]
// Default output: supabase/seed/foods.sql
//
// Load it with:
//   supabase db query --remote --yes -f supabase/seed/foods.sql
//
// Running the SQL again updates the same foods (matched by FCT id) instead of adding copies.
// It overwrites edits made on the Web Admin's Foods page and brings back deleted FNRI foods (without their
// allergen tags), so run it again only for a new FNRI table (Allen, 2026-12-21).
// Rules (see docs/SPEC.md section 5):
//   - values are per 100 g edible portion, copied as they are;
//   - carbohydrate = "Carbohydrate, total";
//   - "-" (no value from FNRI) is stored empty, never 0;
//   - Filipino name "N/A" or "-" is stored empty;
//   - group "Combination Foods/Mixed Dishe" is the same group as R "Combination Foods/Mixed Dishes".

import 'dart:convert';
import 'dart:io';

// The 17 groups as spelled in the files (must match the food_groups table, except R's spelling).
const fileGroups = {
  'A': 'Cereals and Products',
  'B': 'Starchy Roots, Tubers and Products',
  'C': 'Nuts, Dried Beans, Seeds and Products',
  'D': 'Vegetables and Products',
  'E': 'Fruits and Products',
  'F': 'Meat and Other Animals and Products',
  'G': 'Finfish, Shellfish and Other Aquatic Animals and Products',
  'H': 'Eggs and Products',
  'J': 'Milk and Products',
  'K': 'Fats and Oils',
  'M': 'Sugar, Syrup and Confectionery',
  'N': 'Condiments and Spices',
  'P': 'Alcoholic Beverages',
  'Q': 'Non-Alcoholic Beverages',
  'R': 'Combination Foods/Mixed Dishe',
  'S': 'Baby Foods',
  'T': 'Miscellaneous',
};

final problems = <String>[];

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('Usage: dart run tools/import_fct.dart <FCT folder> [output.sql]');
    exit(64);
  }
  final folder = args[0];
  final outPath = args.length > 1 ? args[1] : 'supabase/seed/foods.sql';

  final index = jsonDecode(File('$folder/index.json').readAsStringSync()) as Map<String, dynamic>;
  final indexIds = [for (final i in index['items'] as List) i['id'] as String]..sort();

  final files = Directory(folder)
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json') && !f.path.endsWith('index.json'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  final rows = <String>[];
  final seen = <String>{};
  for (final f in files) {
    final row = readFood(f);
    if (row == null) continue;
    seen.add(row.$1);
    rows.add(row.$2);
  }

  // The files and the index must list exactly the same foods.
  final missingFiles = indexIds.where((id) => !seen.contains(id)).toList();
  final extraFiles = seen.where((id) => !indexIds.contains(id)).toList();
  if (missingFiles.isNotEmpty) problems.add('In index.json but no file: ${missingFiles.join(', ')}');
  if (extraFiles.isNotEmpty) problems.add('File but not in index.json: ${extraFiles.join(', ')}');

  if (problems.isNotEmpty) {
    stderr.writeln('Stopped. Nothing written. Problems found:');
    for (final p in problems) {
      stderr.writeln('  - $p');
    }
    exit(1);
  }

  final out = StringBuffer()
    ..writeln('-- FNRI Philippine Food Composition Table: ${rows.length} foods, values per 100 g edible portion.')
    ..writeln('-- Made by tools/import_fct.dart. Do not edit by hand; run the script again instead.')
    ..writeln('-- Source index generated_at: ${index['generated_at']}')
    ..writeln('begin;')
    ..writeln('insert into public.foods (fct_id, name, alt_name, food_group, edible_portion_pct,')
    ..writeln('  energy_kcal, protein_g, fat_g, carbs_g, fiber_g, sugars_g, sodium_mg) values')
    ..writeln(rows.join(',\n'))
    ..writeln('on conflict (fct_id) do update set')
    ..writeln('  name = excluded.name, alt_name = excluded.alt_name, food_group = excluded.food_group,')
    ..writeln('  edible_portion_pct = excluded.edible_portion_pct, energy_kcal = excluded.energy_kcal,')
    ..writeln('  protein_g = excluded.protein_g, fat_g = excluded.fat_g, carbs_g = excluded.carbs_g,')
    ..writeln('  fiber_g = excluded.fiber_g, sugars_g = excluded.sugars_g, sodium_mg = excluded.sodium_mg,')
    ..writeln('  fnri_edited = false;')
    ..writeln('commit;');

  File(outPath)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(out.toString());
  stdout.writeln('Wrote ${rows.length} foods to $outPath');
}

/// Returns (FCT id, SQL values line), or null after noting a problem.
(String, String)? readFood(File f) {
  final name = f.uri.pathSegments.last;
  final Map<String, dynamic> j;
  try {
    j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  } on FormatException catch (e) {
    problems.add('$name: not valid JSON ($e)');
    return null;
  }

  final id = j['id'] as String?;
  if (id == null || '$id.json' != name) {
    problems.add('$name: id "$id" does not match the file name');
    return null;
  }

  final code = j['food_group_code'] as String?;
  if (fileGroups[code] != j['food_group']) {
    problems.add('$id: unknown food group "$code / ${j['food_group']}"');
    return null;
  }

  final foodName = (j['name'] as String? ?? '').trim();
  if (foodName.isEmpty) problems.add('$id: no name');

  var alt = (j['alternative_name'] as String? ?? '').trim();
  if (alt == 'N/A' || alt == '-') alt = '';

  final edible = j['edible_portion_pct'];
  if (edible != null && (edible is! num || edible <= 0 || edible > 100)) {
    problems.add('$id: edible portion % is "$edible"');
  }

  final values = <String, dynamic>{
    for (final n in [...(j['nutrients'] as List), ...(j['measurements'] as List? ?? [])])
      n['key'] as String: n,
  };

  // required = true: the value must be there (kcal, protein, fat, total carbs).
  String nutrient(String key, {required bool required}) {
    final n = values[key];
    final v = n?['value'];
    if (v == null) {
      final raw = n?['raw_value'];
      if (required) {
        problems.add('$id: no value for $key');
      } else if (n != null && raw != '-') {
        problems.add('$id: $key has an unexpected empty value "$raw"');
      }
      return 'null';
    }
    if (v is! num || v < 0) {
      problems.add('$id: $key is "$v"');
      return 'null';
    }
    return v.toString();
  }

  final cols = [
    sql(id),
    sql(foodName),
    alt.isEmpty ? 'null' : sql(alt),
    sql(code!),
    edible == null ? 'null' : edible.toString(),
    nutrient('energy_calculated_kcal', required: true),
    nutrient('protein_g', required: true),
    nutrient('total_fat_g', required: true),
    nutrient('carbohydrate_total_g', required: true),
    nutrient('fiber_total_dietary_g', required: false),
    nutrient('sugars_total_g', required: false),
    nutrient('sodium_na_mg', required: false),
  ];
  return (id, '  (${cols.join(', ')})');
}

/// A text value for SQL, with single quotes doubled.
String sql(String s) => "'${s.replaceAll("'", "''")}'";
