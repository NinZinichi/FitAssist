-- Step 3.3: Web Admin, Foods page (Allen's choices, 2026-12-21).
-- 1) FNRI foods an admin changed are marked ("FNRI, edited"); rice cups follow the calories (formula 8).
-- 2) Limits that catch typing mistakes, and no two foods with the same English + Filipino name.
-- 3) admin_list_foods(): the page's list, search and filters.
-- 4) admin_food_uses(): what a food is used in, shown before deleting it.
-- 5) admin_save_food() / admin_delete_food(). Saving writes the food and its allergen tags together.
-- All four functions run with the caller's own rights (the table rules from 1.5 and 2.7c still decide)
-- and refuse anyone who is not an admin.

-- ---------------------------------------------------------------
-- 1) Marks and rice cups
-- ---------------------------------------------------------------
alter table public.foods add column fnri_edited boolean not null default false;

create or replace function public.food_before_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Changed through the Web Admin (an import runs as the database owner, not as a signed-in person).
  if new.fct_id is not null and current_user = 'authenticated'
     and (new.name, new.alt_name, new.food_group, new.edible_portion_pct, new.energy_kcal, new.protein_g,
          new.fat_g, new.carbs_g, new.fiber_g, new.sugars_g, new.sodium_mg)
         is distinct from
         (old.name, old.alt_name, old.food_group, old.edible_portion_pct, old.energy_kcal, old.protein_g,
          old.fat_g, old.carbs_g, old.fiber_g, old.sugars_g, old.sodium_mg) then
    new.fnri_edited := true;
  end if;
  -- 1 cup = 200 kcal (formula 8), also after the calories change.
  if new.cup_grams is not null and new.energy_kcal is distinct from old.energy_kcal then
    if new.energy_kcal <= 0 then
      raise exception 'A food logged in cups needs calories above 0' using errcode = 'P0001', hint = 'cup_kcal';
    end if;
    new.cup_grams := round(200 * 100 / new.energy_kcal, 2);
  end if;
  return new;
end;
$$;
revoke execute on function public.food_before_update() from public, anon, authenticated;

create trigger foods_before_update
  before update on public.foods
  for each row execute function public.food_before_update();

-- ---------------------------------------------------------------
-- 2) Limits, all per 100 g. Pure fat is 900 kcal. The parts may add up to 105 g because of rounding
--    (the highest FNRI food is 102.1).
-- ---------------------------------------------------------------
alter table public.foods
  add constraint foods_kcal_max    check (energy_kcal <= 900),
  add constraint foods_grams_max   check (protein_g <= 100 and fat_g <= 100 and carbs_g <= 100
                                          and fiber_g <= 100 and sugars_g <= 100),
  add constraint foods_sodium_max  check (sodium_mg <= 100000),
  add constraint foods_total_grams check (protein_g + fat_g + carbs_g <= 105);

create unique index foods_same_name_uq on public.foods (lower(name), lower(coalesce(alt_name, '')));

-- ---------------------------------------------------------------
-- 3) The list. Search: every word must be in the English name, the Filipino name or the FNRI ID; best
--    matches first, as on the phone. "total" = how many match, for the page buttons.
-- ---------------------------------------------------------------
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
  fnri_edited boolean, updated_at timestamptz,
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
         x.fnri_edited, x.updated_at,
         public.food_allergen_codes(x.id, 'contains'), public.food_allergen_codes(x.id, 'may_contain'),
         x.found_total
  from one_page x
  order by x.rank, x.n, x.a, x.id;
end;
$$;

-- ---------------------------------------------------------------
-- 4) What a food is used in: the dishes by name, and how many users have it in their foods to avoid.
-- ---------------------------------------------------------------
create or replace function public.admin_food_uses(p_id bigint)
returns table (dishes text[], avoided_by bigint)
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  return query select
    coalesce((select array_agg(coalesce(d.alt_name, d.name) order by coalesce(d.alt_name, d.name))
              from public.dish_ingredients i join public.dishes d on d.id = i.dish_id
              where i.food_id = p_id), '{}'),
    (select count(distinct v.user_id) from public.user_avoided_foods v where v.food_id = p_id);
end;
$$;

-- ---------------------------------------------------------------
-- 5) Save and delete
-- ---------------------------------------------------------------
-- p_id empty = a new food (it never gets an FNRI ID). p_updated_at = the food as the admin opened it:
-- when someone else saved it meanwhile, nothing is overwritten. An empty value stays empty, never 0.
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
         j.fiber_g, j.sugars_g, j.sodium_mg
    into v
  from jsonb_to_record(p_food) as j(
    name text, alt_name text, food_group text, edible_portion_pct numeric, energy_kcal numeric,
    protein_g numeric, fat_g numeric, carbs_g numeric, fiber_g numeric, sugars_g numeric, sodium_mg numeric);

  if p_id is null then
    insert into public.foods (name, alt_name, food_group, edible_portion_pct, energy_kcal, protein_g, fat_g,
                              carbs_g, fiber_g, sugars_g, sodium_mg)
    values (v.name, v.alt_name, v.food_group, v.edible_portion_pct, v.energy_kcal, v.protein_g, v.fat_g,
            v.carbs_g, v.fiber_g, v.sugars_g, v.sodium_mg)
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
        fat_g = v.fat_g, carbs_g = v.carbs_g, fiber_g = v.fiber_g, sugars_g = v.sugars_g, sodium_mg = v.sodium_mg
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

-- Logs keep their saved copy; a food used in a dish is refused by the link from 2.7l (error 23503).
create or replace function public.admin_delete_food(p_id bigint)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  delete from public.foods f where f.id = p_id;
  if not found then
    raise exception 'This food no longer exists' using errcode = 'P0002', hint = 'gone';
  end if;
end;
$$;

revoke execute on function public.admin_list_foods(text, text, text, text, bigint, int, int) from public, anon;
revoke execute on function public.admin_food_uses(bigint) from public, anon;
revoke execute on function public.admin_save_food(bigint, timestamptz, jsonb, text[], text[]) from public, anon;
revoke execute on function public.admin_delete_food(bigint) from public, anon;
grant execute on function public.admin_list_foods(text, text, text, text, bigint, int, int) to authenticated;
grant execute on function public.admin_food_uses(bigint) to authenticated;
grant execute on function public.admin_save_food(bigint, timestamptz, jsonb, text[], text[]) to authenticated;
grant execute on function public.admin_delete_food(bigint) to authenticated;
