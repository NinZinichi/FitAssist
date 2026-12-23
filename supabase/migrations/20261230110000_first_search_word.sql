-- A food whose FIRST search word is the text typed comes before the others in its group (Allen, 2026-12-23):
-- "itlog" gives boiled egg before salted and quail eggs. Only the order changes.
create or replace function public.search_foods(p_query text)
returns table (
  id bigint, fct_id text, name text, alt_name text, food_group text,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric,
  contains_allergens text[], may_contain_allergens text[],
  portion_grams numeric, portion_name text, more_portions jsonb, fnri_name text
)
language sql
stable
security invoker
set search_path = ''
as $$
  with q as (
    select replace(replace(replace(regexp_replace(trim(p_query), '\s+', ' ', 'g'), '\', '\\'), '%', '\%'), '_', '\_') as t,
           lower(regexp_replace(trim(p_query), '\s+', ' ', 'g')) as plain
    where char_length(trim(coalesce(p_query, ''))) between 2 and 60
  ),
  w as (
    select array_agg(x) as words from q, unnest(string_to_array(q.t, ' ')) x where x <> ''
  )
  select f.id, f.fct_id, f.shown_name, f.shown_alt_name, f.food_group,
         f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams,
         public.food_allergen_codes(f.id, 'contains'),
         public.food_allergen_codes(f.id, 'may_contain'),
         f.portion_grams, f.portion_name, f.more_portions,
         case when f.fct_id is not null and f.everyday_name is not null then f.name end
  from public.foods f
  cross join q
  cross join w
  cross join lateral (
    select concat_ws(' | ', f.name, f.alt_name, f.everyday_name, f.everyday_name_en, f.search_words) as everything,
           coalesce(f.shown_alt_name, f.shown_name) as big
  ) n
  where f.show_to_users and not exists (
    select 1 from unnest(w.words) x where n.everything not ilike '%' || x || '%'
  )
  order by
    case
      when n.big ilike q.t then 0
      when f.name ilike q.t or f.name ilike q.t || ',%' or f.alt_name ilike q.t or f.alt_name ilike q.t || ',%'
        or n.big ilike q.t || ',%'
        or q.plain = any (regexp_split_to_array(lower(coalesce(f.search_words, '')), '\s*,\s*')) then 1
      else 2
    end,
    f.is_common desc,
    (q.plain = lower(trim(split_part(coalesce(f.search_words, ''), ',', 1)))) desc,
    case
      when f.name ilike q.t || '%' or f.alt_name ilike q.t || '%' or n.big ilike q.t || '%' then 1
      when ' ' || regexp_replace(n.everything, '[^[:alnum:]]+', ' ', 'g') ilike '% ' || q.t || '%' then 2
      else 3
    end,
    n.big, f.name, f.id
  limit 30;
$$;
