-- Step 3.3 (Allen, 2026-12-21): an admin account without a name shows as "Added by admin", not as its email.
-- Same admin_list_foods() as in 20261222100000_food_added_by.sql; only added_by_name changed.
create or replace function public.admin_list_foods(
  p_search   text default null,
  p_group    text default null,
  p_allergen text default null,   -- an allergen code (Contains or May contain), or 'none' = no tags
  p_source   text default null,   -- fnri / edited / added
  p_id       bigint default null, -- one food (its page)
  p_limit    int default 10,
  p_offset   int default 0
)
returns table (
  id bigint, fct_id text, name text, alt_name text, food_group text, edible_portion_pct numeric,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric,
  fnri_edited boolean, added_by_name text, updated_at timestamptz,
  contains_allergens text[], may_contain_allergens text[], total bigint
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  q text := lower(regexp_replace(trim(coalesce(p_search, '')), '\s+', ' ', 'g'));
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  return query
  with hits as (
    select f.*, lower(f.name) as n, lower(coalesce(f.alt_name, '')) as a, count(*) over () as found_total
    from public.foods f
    where (p_id is null or f.id = p_id)
      and (p_group is null or f.food_group = p_group)
      and (p_source is null
           or (p_source = 'fnri'   and f.fct_id is not null and not f.fnri_edited)
           or (p_source = 'edited' and f.fct_id is not null and f.fnri_edited)
           or (p_source = 'added'  and f.fct_id is null))
      and (p_allergen is null
           or (p_allergen = 'none' and not exists (select 1 from public.food_allergens t where t.food_id = f.id))
           or exists (select 1 from public.food_allergens t where t.food_id = f.id and t.allergen = p_allergen))
      and not exists (
        select 1 from regexp_split_to_table(q, ' ') w
        where w <> '' and strpos(lower(concat_ws(' ', f.name, f.alt_name, f.fct_id)), w) = 0)
  ),
  one_page as (
    select x.*, case
        when q = '' then 0
        when lower(x.fct_id) = q or x.n = q or x.a = q or starts_with(x.n, q || ',') or starts_with(x.a, q || ',') then 0
        when starts_with(x.n, q) or starts_with(x.a, q) then 1
        when strpos(' ' || regexp_replace(x.n || ' ' || x.a, '[^[:alnum:]]+', ' ', 'g'), ' ' || q) > 0 then 2
        else 3 end as rank
    from hits x
    order by rank, x.n, x.a, x.id
    limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0)
  )
  select x.id, x.fct_id, x.name, x.alt_name, x.food_group, x.edible_portion_pct,
         x.energy_kcal, x.protein_g, x.fat_g, x.carbs_g, x.fiber_g, x.sugars_g, x.sodium_mg, x.cup_grams,
         x.fnri_edited, case when p.id is not null then coalesce(nullif(concat_ws(' ', p.first_name, p.last_name), ''), 'admin') end, x.updated_at,
         public.food_allergen_codes(x.id, 'contains'), public.food_allergen_codes(x.id, 'may_contain'),
         x.found_total
  from one_page x left join public.profiles p on p.id = x.added_by
  order by x.rank, x.n, x.a, x.id;
end;
$$;
