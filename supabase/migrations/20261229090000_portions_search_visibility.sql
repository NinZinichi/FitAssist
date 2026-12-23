-- Usual portions, rice cup, dishes in the food search, show/hide foods (Allen, 2026-12-23).
-- 1) foods.portion_grams + portion_name ("1 piece"): filled in when an admin adds the food to a dish.
--    Only a starting number: dishes already made and food already logged never change.
-- 2) Rice cup (formula 8): 1 cup of A020 = its usual portion, 160 g (was 200 kcal = 155.04 g).
--    Old logs keep the cup weight they were saved with.
-- 3) search_dishes(): the admin's dishes in the users' food search, also those with the user's allergy
--    (the app marks them) and those above the calories left. recommended_dishes() is unchanged.
-- 4) foods.show_to_users: a hidden food leaves the users' search and recent foods only. It can still be
--    used in dishes and picked as a food to avoid (search_foods_public is unchanged). All start shown.

-- ---------------------------------------------------------------
-- 1) + 4) The new columns
-- ---------------------------------------------------------------
alter table public.foods
  add column portion_grams numeric,
  add column portion_name  text,
  add column show_to_users boolean not null default true,
  add constraint foods_portion_grams check (portion_grams > 0 and portion_grams <= 1000),
  add constraint foods_portion_name  check (char_length(trim(portion_name)) between 1 and 40),
  add constraint foods_portion_both  check (portion_name is null or portion_grams is not null);

-- ---------------------------------------------------------------
-- 2) A food with cups: 1 cup = its usual portion
-- ---------------------------------------------------------------
create or replace function public.food_before_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Changed through the Web Admin (an import runs as the database owner, not as a signed-in person).
  -- The usual portion and "show to users" are our own settings, not FNRI values, so they do not count.
  if new.fct_id is not null and current_user = 'authenticated'
     and (new.name, new.alt_name, new.food_group, new.edible_portion_pct, new.energy_kcal, new.protein_g,
          new.fat_g, new.carbs_g, new.fiber_g, new.sugars_g, new.sodium_mg)
         is distinct from
         (old.name, old.alt_name, old.food_group, old.edible_portion_pct, old.energy_kcal, old.protein_g,
          old.fat_g, old.carbs_g, old.fiber_g, old.sugars_g, old.sodium_mg) then
    new.fnri_edited := true;
  end if;
  if new.cup_grams is not null then
    if new.portion_grams is null then
      raise exception 'A food logged in cups needs the grams of 1 cup' using errcode = 'P0001', hint = 'cup_portion';
    end if;
    new.cup_grams := new.portion_grams;
    new.portion_name := '1 cup';
  end if;
  return new;
end;
$$;

-- Starting portions, for the foods of the team's first dishes. Sources: Food Exchange Lists (FNRI) as
-- quoted in the Consuelo Foundation guide: 1/2 cup cooked rice 80 g, 1 matchbox of meat or fish 30 g,
-- 1 medium egg 60 g, 1 teaspoon of oil 5 g. How many of them is the team's choice (to be checked by the
-- dietitian): 2 x rice, 3 x meat or fish.
update public.foods f
set portion_grams = v.grams, portion_name = v.name
from (values
  ('A020', 160, '1 cup'), ('A021', 160, '1 cup'),
  ('F018', 90, '3 matchboxes'), ('F160', 90, '3 matchboxes'), ('F112', 90, '3 matchboxes'),
  ('F148', 90, '3 matchboxes'), ('G075', 90, '3 matchboxes'), ('G076', 90, '3 matchboxes'),
  ('H003', 60, '1 piece'), ('K008', 5, '1 teaspoon')
) as v(fct_id, grams, name)
where f.fct_id = v.fct_id;

-- ---------------------------------------------------------------
-- 3) + 4) The users' search
-- ---------------------------------------------------------------
create or replace function public.search_foods(p_query text)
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
  where f.show_to_users and not exists (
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

create or replace function public.recent_foods()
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
  join public.foods f on f.id = r.food_id and f.show_to_users
  order by r.last_at desc;
$$;

-- Same matching and order as search_foods(); same columns as recommended_dishes().
create function public.search_dishes(p_query text)
returns table (
  id bigint, name text, alt_name text, serving_grams numeric,
  kcal_per_100 numeric, protein_per_100 numeric, fat_per_100 numeric, carbs_per_100 numeric,
  fiber_per_100 numeric, sugars_per_100 numeric, sodium_per_100 numeric,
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
  ),
  hits as (
    select d.id, d.name, d.alt_name,
      case
        when d.name ilike q.t or d.name ilike q.t || ',%'
          or d.alt_name ilike q.t or d.alt_name ilike q.t || ',%' then 0
        when d.name ilike q.t || '%' or d.alt_name ilike q.t || '%' then 1
        else 2
      end as rank
    from public.dishes d, q, w
    where not exists (
      select 1 from unnest(w.words) x
      where not (d.name ilike '%' || x || '%' or coalesce(d.alt_name, '') ilike '%' || x || '%')
    )
    order by rank, coalesce(d.alt_name, d.name), d.id
    limit 10
  )
  select h.id, h.name, h.alt_name, v.serving_grams,
         v.kcal_per_100, v.protein_per_100, v.fat_per_100, v.carbs_per_100,
         v.fiber_per_100, v.sugars_per_100, v.sodium_per_100,
         public.dish_allergen_codes(h.id, 'contains'), public.dish_allergen_codes(h.id, 'may_contain')
  from hits h
  cross join lateral public.dish_values(h.id) v
  order by h.rank, coalesce(h.alt_name, h.name), h.id;
$$;
revoke execute on function public.search_dishes(text) from public, anon;
grant execute on function public.search_dishes(text) to authenticated;

-- ---------------------------------------------------------------
-- Web Admin: list (plus the new columns and a shown/hidden filter) and save
-- ---------------------------------------------------------------
drop function public.admin_list_foods(text, text, text, text, bigint, int, int);
create function public.admin_list_foods(
  p_search   text default null,
  p_group    text default null,
  p_allergen text default null,   -- an allergen code (Contains or May contain), or 'none' = no tags
  p_source   text default null,   -- fnri / edited / added
  p_id       bigint default null, -- one food (its page)
  p_limit    int default 10,
  p_offset   int default 0,
  p_shown    boolean default null -- true = shown to users, false = hidden
)
returns table (
  id bigint, fct_id text, name text, alt_name text, food_group text, edible_portion_pct numeric,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric,
  fnri_edited boolean, added_by_name text, updated_at timestamptz,
  portion_grams numeric, portion_name text, show_to_users boolean,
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
      and (p_shown is null or f.show_to_users = p_shown)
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
         x.portion_grams, x.portion_name, x.show_to_users,
         public.food_allergen_codes(x.id, 'contains'), public.food_allergen_codes(x.id, 'may_contain'),
         x.found_total
  from one_page x left join public.profiles p on p.id = x.added_by
  order by x.rank, x.n, x.a, x.id;
end;
$$;
revoke execute on function public.admin_list_foods(text, text, text, text, bigint, int, int, boolean) from public, anon;
grant execute on function public.admin_list_foods(text, text, text, text, bigint, int, int, boolean) to authenticated;

-- Same as in 20261222090000_admin_foods.sql plus the three new columns. A page that does not send them
-- (opened before this change) leaves them as they are.
create or replace function public.admin_save_food(
  p_id          bigint,
  p_updated_at  timestamptz,
  p_food        jsonb,
  p_contains    text[],
  p_may_contain text[]
)
returns bigint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v   record;
  now_at timestamptz;
  v_id bigint := p_id;
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;

  select trim(coalesce(j.name, '')) as name, nullif(trim(coalesce(j.alt_name, '')), '') as alt_name,
         j.food_group, j.edible_portion_pct, j.energy_kcal, j.protein_g, j.fat_g, j.carbs_g,
         j.fiber_g, j.sugars_g, j.sodium_mg,
         j.portion_grams, nullif(trim(coalesce(j.portion_name, '')), '') as portion_name,
         coalesce(j.show_to_users, true) as show_to_users
    into v
  from jsonb_to_record(p_food) as j(
    name text, alt_name text, food_group text, edible_portion_pct numeric, energy_kcal numeric,
    protein_g numeric, fat_g numeric, carbs_g numeric, fiber_g numeric, sugars_g numeric, sodium_mg numeric,
    portion_grams numeric, portion_name text, show_to_users boolean);

  if p_id is null then
    insert into public.foods (name, alt_name, food_group, edible_portion_pct, energy_kcal, protein_g, fat_g,
                              carbs_g, fiber_g, sugars_g, sodium_mg, portion_grams, portion_name, show_to_users)
    values (v.name, v.alt_name, v.food_group, v.edible_portion_pct, v.energy_kcal, v.protein_g, v.fat_g,
            v.carbs_g, v.fiber_g, v.sugars_g, v.sodium_mg, v.portion_grams, v.portion_name, v.show_to_users)
    returning id into v_id;
  else
    select f.updated_at into now_at from public.foods f where f.id = p_id for update;
    if not found then
      raise exception 'This food no longer exists' using errcode = 'P0002', hint = 'gone';
    end if;
    if p_updated_at is distinct from now_at then
      raise exception 'Someone else changed this food' using errcode = 'P0001', hint = 'changed';
    end if;
    update public.foods f
    set name = v.name, alt_name = v.alt_name, food_group = v.food_group,
        edible_portion_pct = v.edible_portion_pct, energy_kcal = v.energy_kcal, protein_g = v.protein_g,
        fat_g = v.fat_g, carbs_g = v.carbs_g, fiber_g = v.fiber_g, sugars_g = v.sugars_g, sodium_mg = v.sodium_mg,
        portion_grams = case when p_food ? 'portion_grams' then v.portion_grams else f.portion_grams end,
        portion_name  = case when p_food ? 'portion_name' then v.portion_name else f.portion_name end,
        show_to_users = case when p_food ? 'show_to_users' then v.show_to_users else f.show_to_users end
    where f.id = p_id;
  end if;

  delete from public.food_allergens t where t.food_id = v_id;
  insert into public.food_allergens (food_id, allergen, certainty)
  select v_id, c, 'contains' from unnest(coalesce(p_contains, '{}')) c
  union all
  select v_id, c, 'may_contain' from unnest(coalesce(p_may_contain, '{}')) c;
  return v_id;
end;
$$;
