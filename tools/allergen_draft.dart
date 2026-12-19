// Makes the FIRST allergen list for the FNRI foods, for a person to check.
// It is only a suggestion from the food group and words in the name: nothing
// here goes into the database until the list has been reviewed (SPEC section 5).
//
// Usage (from the project folder):
//   1. Export the foods:
//      echo "select fct_id, food_group, name, coalesce(alt_name,'') alt from foods order by fct_id;" > foods.sql
//      supabase db query --remote --read-only -o csv -f foods.sql > foods.csv
//   2. dart run tools/allergen_draft.dart foods.csv [tools/allergen_review.csv]
//
// Output: one row per food and allergen, with "Sure" (the group or the name
// says it outright) or "Check" (the food usually has it, but recipes differ),
// the reason, and empty Keep / Note columns for the reviewer.
//
// Allergens are the app's list (table `allergens`): seafood, eggs, dairy,
// peanuts, soy_gluten (soy and gluten are one choice in the app).

import 'dart:io';

class Rule {
  const Rule(this.allergen, this.sure, this.pattern, this.why, {this.unless});
  final String allergen;
  final bool sure;
  final RegExp pattern;
  final String why;

  /// Words that cancel the rule, e.g. "coconut milk" is not dairy.
  final RegExp? unless;
}

RegExp _words(String words) =>
    RegExp(r'\b(' + words + r')\b', caseSensitive: false);

const groupRules = {
  'G': ('seafood', 'Food group G (fish, shellfish, other aquatic animals)'),
  'H': ('eggs', 'Food group H (eggs and products)'),
  'J': ('dairy', 'Food group J (milk and products)'),
};

final rules = <Rule>[
  // Seafood
  Rule(
    'seafood',
    true,
    _words(
      r'fish|shrimps?|prawns?|crabs?|squids?|clams?|oysters?|mussels?|'
      r'anchov\w*|tuna|sardines?|milkfish|bangus|tilapia|lobsters?|octopus|'
      r'scallops?|shellfish|sea hare|bagoong|patis|alamang|hipon|alimango|'
      r'talaba|tulya|dilis|isda|tahong|kroepeck|lukot',
    ),
    'name says fish or shellfish',
  ),
  Rule(
    'seafood',
    false,
    _words(r'worcestershire'),
    'Worcestershire sauce is usually made with anchovies',
  ),

  // Eggs
  Rule(
    'eggs',
    true,
    _words(
      r'eggs?|itlog|omelets?|omelette|leche flan|custard|yema|mayonnaise|'
      r'balut|penoy|meringue',
    ),
    'name says egg (or a food made mostly of egg)',
    unless: _words(r'custard apple|anonas|fish roe|roe'),
  ),
  Rule(
    'eggs',
    false,
    _words(
      r'cakes?|cupcakes?|mamon|chiffon|hotcakes?|pancakes?|waffles?|'
      r'brownies|lady finger|brohas|pianono|ensaymada|bunuelos|'
      r'macaroni salad|carbonara|morcon|embutido|pies?|polvoron|cookies',
    ),
    'usually made with egg; recipes differ',
    unless: _words(r'cake flour'),
  ),

  // Dairy
  Rule(
    'dairy',
    true,
    _words(
      r'milk|cheese|keso|kesong|butter|buttermilk|cream|yog(h)?urt|gatas|'
      r'leche|condensed|evaporated|whey|ghee|sorbetes|krema',
    ),
    'name says milk, cheese, butter or cream',
    unless: _words(
      r'coconut milk|cocomilk|coco milk|soy milk|soya milk|milk fish|'
      r'peanut butter|butter beans?|cocoa butter|non-dairy|cream crackers?|'
      r'cream of tartar|human|breast milk|soybean|soy|soya|coconut|taho|tahu',
    ),
  ),
  Rule(
    'dairy',
    false,
    _words(
      r'cakes?|cupcakes?|mamon|chiffon|cookies|bread|pan de \w+|tinapay|'
      r'chocolate|choc|polvoron|carbonara|hotcakes?|pancakes?|waffles?|'
      r'pastillas|pastilyas|fudge|biscuits?|ensaymada|non-dairy|champorado',
    ),
    'usually made with milk or butter; recipes differ',
    unless: _words(r'cake flour'),
  ),

  // Peanuts
  Rule(
    'peanuts',
    true,
    _words(r'peanuts?|mani|groundnuts?'),
    'name says peanut (mani)',
  ),
  Rule(
    'peanuts',
    false,
    _words(r'kare-kare'),
    'kare-kare is usually made with peanut sauce',
  ),

  // Soy / gluten (one choice in the app)
  Rule(
    'soy_gluten',
    true,
    _words(
      r'soy\w*|soya|tofu|tokwa|taho|toyo|tausi|tawsi|tahure|miso|bean curd|'
      r'utaw|black beans',
    ),
    'name says soy (soybean, tofu, soy sauce, tausi)',
    unless: _words(r'soya oil|soybean oil|soy oil'),
  ),
  Rule(
    'soy_gluten',
    true,
    _words(
      r'wheat|bread|tinapay|pan de \w+|pandesal|spaghetti|macaroni|pasta|'
      r'miki|misua|miswa|mami|canton|siopao|steamed bun|pizza|sandwich|'
      r'hamburger sandwich|cheeseburger|barley|rye|malt|beer|breaded|wonton|siomai|'
      r'molo',
    ),
    'name says wheat, bread, pasta or another wheat food (gluten)',
    unless: _words(r'sandwich spread'),
  ),
  Rule(
    'soy_gluten',
    false,
    _words(
      r'noodles?|vermicelli|biscuits?|crackers?|cookies|cakes?|cupcakes?|'
      r'mamon|chiffon|monay|ensaymada|buns?|rolls?|pies?|empanada|lumpia|'
      r'spring roll|hotcakes?|pancakes?|waffles?|flour|cereals?|oats?|'
      r'oatmeal|dumplings?|alphabet|bunuelos|'
      r'biscocho|brownies|polvoron|cone|wafers?|pretzels?|donuts?|'
      r'doughnuts?|bouillon|worcestershire|carbonara|kroepeck',
    ),
    'usually made with wheat flour or soy; recipes differ',
    unless: _words(
      r'bihon|sotanghon|rice noodles?|rice flour|corn flour|cornmeal|'
      r'cassava flour|coconut flour|rice cakes?|cassava cake',
    ),
  ),
  Rule(
    'soy_gluten',
    false,
    _words(r'soya oil|soybean oil|soy oil'),
    'cooked in soy oil; refined soy oil rarely causes a reaction',
  ),
  Rule(
    'soy_gluten',
    false,
    _words(r'patty|patties|meat balls?|meatballs?|nuggets?|hotdog|sausages?'),
    'may have bread crumbs, flour or soy filler; recipes differ',
  ),
];

const allergenNames = {
  'seafood': 'Seafood / Fish',
  'eggs': 'Eggs',
  'dairy': 'Dairy',
  'peanuts': 'Peanuts',
  'soy_gluten': 'Soy / Gluten',
};

/// Reads a CSV file (quoted fields, commas inside quotes).
List<List<String>> readCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      row.add(field.toString());
      field.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(field.toString());
      field.clear();
      if (row.any((f) => f.isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      field.write(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  return rows;
}

String csvField(String s) =>
    RegExp(r'[",\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      'Usage: dart run tools/allergen_draft.dart foods.csv [output.csv]',
    );
    exit(64);
  }
  final out = args.length > 1 ? args[1] : 'tools/allergen_review.csv';
  final rows = readCsv(File(args[0]).readAsStringSync());
  final header = rows.first;
  final iId = header.indexOf('fct_id');
  final iGroup = header.indexOf('food_group');
  final iName = header.indexOf('name');
  final iAlt = header.indexOf('alt');
  if ([iId, iGroup, iName, iAlt].contains(-1)) {
    stderr.writeln('The CSV needs the columns fct_id, food_group, name, alt.');
    exit(65);
  }

  final lines = <String>[
    'fct_id,food_name,filipino_name,food_group,allergen,how_sure,why,keep,note',
  ];
  final counts = {
    for (final a in allergenNames.keys) a: {'Sure': 0, 'Check': 0},
  };
  final foods = <String>{};

  for (final r in rows.skip(1)) {
    final id = r[iId], group = r[iGroup], name = r[iName], alt = r[iAlt];
    final text = '$name | $alt';
    // allergen -> (sure?, reasons)
    final found = <String, (bool, List<String>)>{};
    void add(String allergen, bool sure, String why) {
      final old = found[allergen];
      final reasons = [...?old?.$2];
      if (!reasons.contains(why)) reasons.add(why);
      found[allergen] = ((old?.$1 ?? false) || sure, reasons);
    }

    final g = groupRules[group];
    if (g != null) add(g.$1, true, g.$2);
    for (final rule in rules) {
      if (!rule.pattern.hasMatch(text)) continue;
      if (rule.unless != null && rule.unless!.hasMatch(text)) continue;
      add(rule.allergen, rule.sure, rule.why);
    }

    for (final a in allergenNames.keys) {
      final hit = found[a];
      if (hit == null) continue;
      final how = hit.$1 ? 'Sure' : 'Check';
      counts[a]![how] = counts[a]![how]! + 1;
      foods.add(id);
      lines.add(
        [
          id,
          name,
          alt,
          group,
          allergenNames[a]!,
          how,
          hit.$2.join('; '),
          '',
          '',
        ].map(csvField).join(','),
      );
    }
  }

  // Byte-order mark so Excel opens the Filipino letters (ñ) correctly.
  File(out).writeAsStringSync('\uFEFF${lines.join('\r\n')}\r\n');
  stdout.writeln(
    'Wrote ${lines.length - 1} rows for ${foods.length} foods '
    'to $out',
  );
  for (final e in counts.entries) {
    stdout.writeln(
      '  ${allergenNames[e.key]!.padRight(15)} '
      'Sure ${e.value['Sure']}, Check ${e.value['Check']}',
    );
  }
}
