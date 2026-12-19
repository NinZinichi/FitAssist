-- Step 2.7: better food search order (found while testing: "rice" listed 40+ foods starting with
-- "Rice"/"Ricefield" A-Z, so plain boiled rice, A020, was cut off at 30).
-- Now:
--   * several words: every word must be in the English or Filipino name ("rice boiled" finds A020)
--   * order: 0) the name's first part is exactly the text ("Rice, well-milled, boiled" for "rice")
--            1) the name starts with the text   2) a word starts with the text   3) the rest;
--     A-Z inside each group; at most 30 results; 2 to 60 letters.

create or replace function public.search_foods(p_query text)
returns table (
  id bigint, fct_id text, name text, alt_name text, food_group text,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric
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
         f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams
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
