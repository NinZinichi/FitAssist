// Turns the reviewed allergen list (tools/allergen_review.csv) into the
// migration that creates and fills `food_allergens`.
//
// Usage (from the project folder):
//   dart run tools/allergen_sql.dart [tools/allergen_review.csv] [output.sql]
//
// Rules (Allen, 2026-12-19):
//   - a row with keep = N is left out; every other row is accepted;
//   - how_sure "Sure" -> certainty 'contains' ("Contains" pill),
//     "Check" -> 'may_contain' ("May contain" pill);
//   - foods are matched by FCT id, so the same list works on any copy of the
//     foods table.

import 'dart:io';

import 'allergen_draft.dart' show readCsv;

const codes = {
  'Seafood / Fish': 'seafood',
  'Eggs': 'eggs',
  'Dairy': 'dairy',
  'Peanuts': 'peanuts',
  'Soy / Gluten': 'soy_gluten',
};

const defaultOut = 'supabase/migrations/20261219190000_food_allergens.sql';

void main(List<String> args) {
  final input = args.isNotEmpty ? args[0] : 'tools/allergen_review.csv';
  final out = args.length > 1 ? args[1] : defaultOut;
  var text = File(input).readAsStringSync();
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final rows = readCsv(text);
  final h = rows.first;
  int col(String name) {
    final i = h.indexOf(name);
    if (i < 0) {
      stderr.writeln('Missing column "$name" in $input');
      exit(65);
    }
    return i;
  }

  final iId = col('fct_id'), iAllergen = col('allergen');
  final iSure = col('how_sure'), iKeep = col('keep');

  final values = <String>[];
  final seen = <String>{};
  var skipped = 0;
  for (final r in rows.skip(1)) {
    String at(int i) => i < r.length ? r[i].trim() : '';
    if (at(iKeep).toUpperCase() == 'N') {
      skipped++;
      continue;
    }
    final id = at(iId);
    final code = codes[at(iAllergen)];
    final how = at(iSure);
    if (!RegExp(r'^[A-Z][0-9]{3}$').hasMatch(id) ||
        code == null ||
        (how != 'Sure' && how != 'Check')) {
      stderr.writeln('Bad row: ${r.join(',')}');
      exit(65);
    }
    if (!seen.add('$id/$code')) continue; // same food + allergen twice
    final certainty = how == 'Sure' ? 'contains' : 'may_contain';
    values.add("  ('$id', '$code', '$certainty')");
  }

  final sql = StringBuffer()
    ..writeln(
      '-- Allergen tags for the FNRI foods (Allen, 2026-12-19; SPEC section 5).',
    )
    ..writeln(
      '-- The FNRI table has no allergen data. The list was made from the food group and',
    )
    ..writeln(
      '-- words in the name (tools/allergen_draft.dart), accepted by Allen, with 2 rows left',
    )
    ..writeln(
      '-- out (breast milk as dairy, ant eggs as eggs); made by tools/allergen_sql.dart.',
    )
    ..writeln(
      '--   contains    = the group or the name says it ("Contains" pill)',
    )
    ..writeln(
      '--   may_contain = usually has it, recipes differ ("May contain" pill)',
    )
    ..writeln(
      '-- Admins can change tags (later in the web admin); users can only read them.',
    )
    ..writeln('-- No tag does not mean "safe", only that none is known.')
    ..writeln()
    ..writeln('create table public.food_allergens (')
    ..writeln(
      '  food_id   bigint not null references public.foods (id) on delete cascade,',
    )
    ..writeln('  allergen  text   not null references public.allergens (code),')
    ..writeln(
      "  certainty text   not null check (certainty in ('contains', 'may_contain')),",
    )
    ..writeln('  primary key (food_id, allergen)')
    ..writeln(');')
    ..writeln()
    ..writeln('alter table public.food_allergens enable row level security;')
    ..writeln(
      'create policy "food_allergens: read" on public.food_allergens for select to authenticated using (true);',
    )
    ..writeln(
      'create policy "food_allergens: admin write" on public.food_allergens for all to authenticated',
    )
    ..writeln(
      '  using ((select public.is_admin())) with check ((select public.is_admin()));',
    )
    ..writeln('revoke all on public.food_allergens from anon, authenticated;')
    ..writeln(
      'grant select, insert, update, delete on public.food_allergens to authenticated;',
    )
    ..writeln()
    ..writeln(
      '-- ${values.length} tags (rows with keep = N left out: $skipped)',
    )
    ..writeln(
      'insert into public.food_allergens (food_id, allergen, certainty)',
    )
    ..writeln('select f.id, v.allergen, v.certainty')
    ..writeln('from (values')
    ..writeln(values.join(',\n'))
    ..writeln(') as v (fct_id, allergen, certainty)')
    ..writeln('join public.foods f on f.fct_id = v.fct_id')
    ..writeln('on conflict (food_id, allergen) do nothing;')
    ..write(_functions);

  File(out).writeAsStringSync(sql.toString());
  stdout.writeln(
    'Wrote ${values.length} tags to $out ($skipped rows marked N left out)',
  );
}

// search_foods() and recent_foods() also return each food's tags, in the
// order of the app's allergy list (allergens.sort_order).
const _functions = r'''

-- ---------------------------------------------------------------
-- Food search and recent foods also return the tags:
--   contains_allergens, may_contain_allergens (allergen codes, list order)
-- (Same search rules as 20261219173000_meals_search_order.sql.)
-- ---------------------------------------------------------------
create or replace function public.food_allergen_codes(p_food bigint, p_certainty text)
returns text[]
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(array_agg(a.allergen order by g.sort_order), '{}')
  from public.food_allergens a
  join public.allergens g on g.code = a.allergen
  where a.food_id = p_food and a.certainty = p_certainty;
$$;

revoke execute on function public.food_allergen_codes(bigint, text) from public, anon;
grant execute on function public.food_allergen_codes(bigint, text) to authenticated;

drop function public.search_foods(text);
create function public.search_foods(p_query text)
returns table (
  id bigint, fct_id text, name text, alt_name text, food_group text,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric,
  contains_allergens text[], may_contain_allergens text[]
)
language sql
stable
security invoker
set search_path = ''
as $$
  with q as (
    select replace(replace(replace(regexp_replace(trim(p_query), '\s+', ' ', 'g'), '\', '\\'), '%', '\%'), '_', '\_') as t
    where char_length(trim(coalesce(p_query, ''))) between 2 and 60
  ),
  w as (
    select array_agg(x) as words from q, unnest(string_to_array(q.t, ' ')) x where x <> ''
  )
  select f.id, f.fct_id, f.name, f.alt_name, f.food_group,
         f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams,
         public.food_allergen_codes(f.id, 'contains'),
         public.food_allergen_codes(f.id, 'may_contain')
  from public.foods f, q, w
  where not exists (
    select 1 from unnest(w.words) x
    where not (f.name ilike '%' || x || '%' or coalesce(f.alt_name, '') ilike '%' || x || '%')
  )
  order by
    case
      when f.name ilike q.t or f.name ilike q.t || ',%'
        or f.alt_name ilike q.t or f.alt_name ilike q.t || ',%' then 0
      when f.name ilike q.t || '%' or f.alt_name ilike q.t || '%' then 1
      when ' ' || regexp_replace(f.name, '[^[:alnum:]]+', ' ', 'g') ilike '% ' || q.t || '%'
        or ' ' || regexp_replace(coalesce(f.alt_name, ''), '[^[:alnum:]]+', ' ', 'g') ilike '% ' || q.t || '%' then 2
      else 3
    end,
    f.name, f.alt_name nulls first, f.id
  limit 30;
$$;

revoke execute on function public.search_foods(text) from public, anon;
grant execute on function public.search_foods(text) to authenticated;

drop function public.recent_foods();
create function public.recent_foods()
returns table (
  id bigint, fct_id text, name text, alt_name text, food_group text,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric,
  contains_allergens text[], may_contain_allergens text[]
)
language sql
stable
security invoker
set search_path = ''
as $$
  select f.id, f.fct_id, f.name, f.alt_name, f.food_group,
         f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams,
         public.food_allergen_codes(f.id, 'contains'),
         public.food_allergen_codes(f.id, 'may_contain')
  from (
    select l.food_id, max(l.created_at) as last_at
    from public.food_logs l
    where l.user_id = (select auth.uid()) and l.food_id is not null
    group by l.food_id
    order by last_at desc
    limit 10
  ) r
  join public.foods f on f.id = r.food_id
  order by r.last_at desc;
$$;

revoke execute on function public.recent_foods() from public, anon;
grant execute on function public.recent_foods() to authenticated;
''';
