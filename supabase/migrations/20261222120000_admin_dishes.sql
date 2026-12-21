-- Step 3.4: Web Admin, Dishes page (Allen's choices, 2026-12-21).
-- 1) dish_ingredients: a line is a food from the list OR an ingredient the admin typed in ("own_" columns,
--    values per 100 g). A typed-in ingredient belongs to that one dish. The same food may be used twice.
-- 2) dishes: who added it (like foods.added_by), the 8 starting meals, no two dishes with one English name.
-- 3) dish_total() / dish_total_allergens(): the only place where a recipe is added up (formula 6). Used for
--    saved dishes (dish_values, dish_allergen_codes) and for the form's numbers while typing.
-- 4) recommended_dishes(): also hides a dish when a typed-in ingredient's name has an allergy the user typed.
-- 5) The page's functions. They run with the caller's own rights and refuse anyone who is not an admin.
-- Food logs are not touched: they keep their saved copy (2.7l).

-- ---------------------------------------------------------------
-- 1) Ingredients
-- ---------------------------------------------------------------
alter table public.dish_ingredients drop constraint dish_ingredients_pkey;
alter table public.dish_ingredients
  add column id bigint generated always as identity primary key,   -- also the order of the lines
  alter column food_id drop not null,
  add column own_name        text,
  add column own_kcal        numeric,
  add column own_protein_g   numeric,
  add column own_fat_g       numeric,
  add column own_carbs_g     numeric,
  add column own_fiber_g     numeric,   -- empty = no data, not 0
  add column own_sugars_g    numeric,
  add column own_sodium_mg   numeric,
  add column own_contains    text[],
  add column own_may_contain text[],
  add constraint dish_ingredients_food_or_own check (
    (food_id is not null
      and num_nonnulls(own_name, own_kcal, own_protein_g, own_fat_g, own_carbs_g, own_fiber_g, own_sugars_g,
                       own_sodium_mg, own_contains, own_may_contain) = 0)
    or (food_id is null
      and num_nulls(own_name, own_kcal, own_protein_g, own_fat_g, own_carbs_g, own_contains, own_may_contain) = 0)),
  -- the same limits as foods (3.3)
  add constraint dish_ingredients_own_name check (char_length(trim(own_name)) between 1 and 150),
  add constraint dish_ingredients_own_values check (
    own_kcal between 0 and 900 and own_protein_g between 0 and 100 and own_fat_g between 0 and 100
    and own_carbs_g between 0 and 100 and own_fiber_g between 0 and 100 and own_sugars_g between 0 and 100
    and own_sodium_mg between 0 and 100000 and own_protein_g + own_fat_g + own_carbs_g <= 105),
  add constraint dish_ingredients_own_allergens check (
    own_contains <@ array['seafood', 'eggs', 'dairy', 'peanuts', 'soy_gluten']
    and own_may_contain <@ array['seafood', 'eggs', 'dairy', 'peanuts', 'soy_gluten']
    and not own_contains && own_may_contain);
create index dish_ingredients_dish_idx on public.dish_ingredients (dish_id);

-- ---------------------------------------------------------------
-- 2) Dishes
-- ---------------------------------------------------------------
alter table public.dishes drop constraint dishes_name_key;
create unique index dishes_same_name_uq on public.dishes (lower(trim(name)));

-- added_by is empty for the starting meals, and when that admin's account was deleted.
alter table public.dishes
  add column added_by uuid references auth.users (id) on delete set null,
  add column starting_meal boolean not null default false;
create index dishes_added_by_idx on public.dishes (added_by) where added_by is not null;
update public.dishes set starting_meal = true;   -- the 8 from 2.7l

create or replace function public.dish_set_added_by()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Written by the database, never by the page; deleting an account (runs as the database owner) may empty it.
  if current_user = 'authenticated' then
    if tg_op = 'UPDATE' then
      new.added_by := old.added_by;
      new.starting_meal := old.starting_meal;
    else
      new.added_by := auth.uid();
      new.starting_meal := false;
    end if;
  end if;
  return new;
end;
$$;
revoke execute on function public.dish_set_added_by() from public, anon, authenticated;

create trigger dishes_set_added_by
  before insert or update on public.dishes
  for each row execute function public.dish_set_added_by();

-- ---------------------------------------------------------------
-- 3) A recipe added up. Fiber, sugars and sodium stay empty when any ingredient has no value.
-- ---------------------------------------------------------------
create function public.dish_total(p_lines public.dish_ingredients[])
returns table (
  serving_grams numeric, kcal_per_100 numeric, protein_per_100 numeric, fat_per_100 numeric,
  carbs_per_100 numeric, fiber_per_100 numeric, sugars_per_100 numeric, sodium_per_100 numeric
)
language sql
stable
security invoker
set search_path = ''
as $$
  with v as (
    select i.grams as g,
           coalesce(f.energy_kcal, i.own_kcal)      as kcal,
           coalesce(f.protein_g,   i.own_protein_g) as protein,
           coalesce(f.fat_g,       i.own_fat_g)     as fat,
           coalesce(f.carbs_g,     i.own_carbs_g)   as carbs,
           coalesce(f.fiber_g,     i.own_fiber_g)   as fiber,
           coalesce(f.sugars_g,    i.own_sugars_g)  as sugars,
           coalesce(f.sodium_mg,   i.own_sodium_mg) as sodium
    from unnest(p_lines) i
    left join public.foods f on f.id = i.food_id
  )
  select sum(g),
         sum(kcal * g) / sum(g), sum(protein * g) / sum(g), sum(fat * g) / sum(g), sum(carbs * g) / sum(g),
         case when count(fiber)  = count(*) then sum(fiber * g)  / sum(g) end,
         case when count(sugars) = count(*) then sum(sugars * g) / sum(g) end,
         case when count(sodium) = count(*) then sum(sodium * g) / sum(g) end
  from v
  having count(*) > 0;
$$;

-- "contains" if any ingredient contains it, otherwise "may_contain". In the app's list order.
create function public.dish_total_allergens(p_lines public.dish_ingredients[], p_certainty text)
returns text[]
language sql
stable
security invoker
set search_path = ''
as $$
  with tags as (
    select a.allergen, a.certainty = 'contains' as sure
    from unnest(p_lines) i join public.food_allergens a on a.food_id = i.food_id
    union all
    select c, true  from unnest(p_lines) i, unnest(i.own_contains) c
    union all
    select c, false from unnest(p_lines) i, unnest(i.own_may_contain) c
  ),
  t as (
    select tags.allergen, case when bool_or(tags.sure) then 'contains' else 'may_contain' end as certainty
    from tags group by tags.allergen
  )
  select coalesce(array_agg(t.allergen order by g.sort_order), '{}')
  from t join public.allergens g on g.code = t.allergen
  where t.certainty = p_certainty;
$$;

create or replace function public.dish_values(p_dish bigint)
returns table (
  serving_grams numeric, kcal_per_100 numeric, protein_per_100 numeric, fat_per_100 numeric,
  carbs_per_100 numeric, fiber_per_100 numeric, sugars_per_100 numeric, sodium_per_100 numeric
)
language sql
stable
security invoker
set search_path = ''
as $$
  select * from public.dish_total(
    (select array_agg(i) from public.dish_ingredients i where i.dish_id = p_dish));
$$;

create or replace function public.dish_allergen_codes(p_dish bigint, p_certainty text)
returns text[]
language sql
stable
security invoker
set search_path = ''
as $$
  select public.dish_total_allergens(
    (select array_agg(i) from public.dish_ingredients i where i.dish_id = p_dish), p_certainty);
$$;

-- ---------------------------------------------------------------
-- 4) Recommended meals. A typed ("Others") allergy, e.g. "mushrooms, squid", is compared part by part with the
--    names of typed-in ingredients (capital letters and a last "s" do not matter): "Mushroom sauce" is hidden.
-- ---------------------------------------------------------------
create or replace function public.recommended_dishes()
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
  select d.id, d.name, d.alt_name, v.serving_grams,
         v.kcal_per_100, v.protein_per_100, v.fat_per_100, v.carbs_per_100,
         v.fiber_per_100, v.sugars_per_100, v.sodium_per_100, c.contains, c.may_contain
  from public.dishes d
  cross join lateral public.dish_values(d.id) v
  cross join lateral (
    select public.dish_allergen_codes(d.id, 'contains') as contains,
           public.dish_allergen_codes(d.id, 'may_contain') as may_contain) c
  where not exists (
          select 1 from public.user_allergies u
          where u.user_id = (select auth.uid()) and u.allergen = any (c.contains || c.may_contain))
    and not exists (
          select 1
          from public.dish_ingredients i
          join public.user_avoided_foods x on x.food_id = i.food_id
          where i.dish_id = d.id and x.user_id = (select auth.uid()))
    and not exists (
          select 1
          from public.user_allergies u
          cross join lateral regexp_split_to_table(lower(u.other_name), '\s*([,;/&]|\mand\M|\mat\M)\s*') part
          cross join lateral (select regexp_replace(trim(part), '(..)s$', '\1') as word) w
          join public.dish_ingredients i on i.dish_id = d.id and i.own_name is not null
          where u.user_id = (select auth.uid()) and char_length(w.word) >= 2
            and strpos(lower(i.own_name), w.word) > 0)
  order by coalesce(d.alt_name, d.name), d.id;
$$;

-- The same food twice in a dish: its name only once.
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
              from public.dishes d
              where exists (select 1 from public.dish_ingredients i where i.dish_id = d.id and i.food_id = p_id)), '{}'),
    (select count(distinct v.user_id) from public.user_avoided_foods v where v.food_id = p_id);
end;
$$;

-- ---------------------------------------------------------------
-- 5) The page
-- ---------------------------------------------------------------
-- The list: every word must be in the English or Filipino name; best matches first. Values are for one serving.
create function public.admin_list_dishes(
  p_search   text default null,
  p_allergen text default null,   -- an allergen code (Contains or May contain), or 'none' = no tags
  p_id       bigint default null, -- one dish (its page)
  p_limit    int default 10,
  p_offset   int default 0
)
returns table (
  id bigint, name text, alt_name text, serving_grams numeric, energy_kcal numeric, protein_g numeric,
  fat_g numeric, carbs_g numeric, contains_allergens text[], may_contain_allergens text[],
  added_by_name text, updated_at timestamptz, total bigint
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
    select d.*, lower(d.name) as n, lower(coalesce(d.alt_name, '')) as a, c.contains, c.may_contain,
           count(*) over () as found_total
    from public.dishes d
    cross join lateral (
      select public.dish_allergen_codes(d.id, 'contains') as contains,
             public.dish_allergen_codes(d.id, 'may_contain') as may_contain) c
    where (p_id is null or d.id = p_id)
      and (p_allergen is null
           or (p_allergen = 'none' and c.contains = '{}' and c.may_contain = '{}')
           or p_allergen = any (c.contains || c.may_contain))
      and not exists (
        select 1 from regexp_split_to_table(q, ' ') w
        where w <> '' and strpos(lower(concat_ws(' ', d.name, d.alt_name)), w) = 0)
  )
  select h.id, h.name, h.alt_name, v.serving_grams,
         round(v.kcal_per_100 * v.serving_grams / 100, 2), round(v.protein_per_100 * v.serving_grams / 100, 2),
         round(v.fat_per_100 * v.serving_grams / 100, 2), round(v.carbs_per_100 * v.serving_grams / 100, 2),
         h.contains, h.may_contain,
         case when h.starting_meal then 'admin'
              when p.id is not null then coalesce(nullif(concat_ws(' ', p.first_name, p.last_name), ''), 'admin') end,
         h.updated_at, h.found_total
  from hits h
  left join lateral public.dish_values(h.id) v on true
  left join public.profiles p on p.id = h.added_by
  order by case when q = '' then 0
                when h.n = q or h.a = q then 0
                when starts_with(h.n, q) or starts_with(h.a, q) then 1
                when strpos(' ' || regexp_replace(h.n || ' ' || h.a, '[^[:alnum:]]+', ' ', 'g'), ' ' || q) > 0 then 2
                else 3 end, h.n, h.id
  limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0);
end;
$$;

-- A dish's lines in their order. food_id empty = typed in. Values per 100 g.
create function public.admin_dish_lines(p_id bigint)
returns table (
  food_id bigint, name text, alt_name text, grams numeric, energy_kcal numeric, protein_g numeric, fat_g numeric,
  carbs_g numeric, fiber_g numeric, sugars_g numeric, sodium_mg numeric,
  contains_allergens text[], may_contain_allergens text[]
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  return query
  select i.food_id, coalesce(f.name, i.own_name), f.alt_name, i.grams,
         coalesce(f.energy_kcal, i.own_kcal), coalesce(f.protein_g, i.own_protein_g), coalesce(f.fat_g, i.own_fat_g),
         coalesce(f.carbs_g, i.own_carbs_g), coalesce(f.fiber_g, i.own_fiber_g), coalesce(f.sugars_g, i.own_sugars_g),
         coalesce(f.sodium_mg, i.own_sodium_mg),
         public.dish_total_allergens(array[i], 'contains'), public.dish_total_allergens(array[i], 'may_contain')
  from public.dish_ingredients i
  left join public.foods f on f.id = i.food_id
  where i.dish_id = p_id
  order by i.id;
end;
$$;

-- What one serving comes to while the admin is typing. Nothing is saved. p_lines uses the table's column names.
create function public.admin_dish_preview(p_lines jsonb)
returns table (
  serving_grams numeric, energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  contains_allergens text[], may_contain_allergens text[]
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  lines public.dish_ingredients[];
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  select array_agg(jsonb_populate_record(null::public.dish_ingredients, x)) into lines
  from jsonb_array_elements(p_lines) x;
  if exists (select 1 from unnest(lines) i
             where i.food_id is not null and not exists (select 1 from public.foods f where f.id = i.food_id)) then
    raise exception 'A food in this dish no longer exists' using errcode = 'P0002', hint = 'food_gone';
  end if;
  return query
  select v.serving_grams, round(v.kcal_per_100 * v.serving_grams / 100, 2), round(v.protein_per_100 * v.serving_grams / 100, 2),
         round(v.fat_per_100 * v.serving_grams / 100, 2), round(v.carbs_per_100 * v.serving_grams / 100, 2),
         public.dish_total_allergens(lines, 'contains'), public.dish_total_allergens(lines, 'may_contain')
  from public.dish_total(lines) v;
end;
$$;

-- Saves the dish and all its lines together. p_id empty = a new dish. p_updated_at = the dish as the admin
-- opened it: when someone else saved it meanwhile, nothing is overwritten.
create function public.admin_save_dish(
  p_id         bigint,
  p_updated_at timestamptz,
  p_name       text,
  p_alt_name   text,
  p_lines      jsonb
)
returns bigint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_name text := trim(coalesce(p_name, ''));
  v_alt  text := nullif(trim(coalesce(p_alt_name, '')), '');
  now_at timestamptz;
  v_id   bigint := p_id;
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  if coalesce(jsonb_array_length(p_lines), 0) not between 1 and 50 then
    raise exception 'A dish needs 1 to 50 ingredients' using errcode = 'P0001', hint = 'ingredients';
  end if;

  if p_id is null then
    insert into public.dishes (name, alt_name) values (v_name, v_alt) returning id into v_id;
  else
    select d.updated_at into now_at from public.dishes d where d.id = p_id for update;
    if not found then
      raise exception 'This dish no longer exists' using errcode = 'P0002', hint = 'gone';
    end if;
    if p_updated_at is distinct from now_at then
      raise exception 'Someone else changed this dish' using errcode = 'P0001', hint = 'changed';
    end if;
    -- always written, so updated_at also moves when only the ingredients changed
    update public.dishes d set name = v_name, alt_name = v_alt where d.id = p_id;
    delete from public.dish_ingredients i where i.dish_id = p_id;
  end if;

  insert into public.dish_ingredients (dish_id, food_id, grams, own_name, own_kcal, own_protein_g, own_fat_g,
      own_carbs_g, own_fiber_g, own_sugars_g, own_sodium_mg, own_contains, own_may_contain)
  select v_id, r.food_id, r.grams, trim(r.own_name), r.own_kcal, r.own_protein_g, r.own_fat_g,
         r.own_carbs_g, r.own_fiber_g, r.own_sugars_g, r.own_sodium_mg, r.own_contains, r.own_may_contain
  from jsonb_array_elements(p_lines) with ordinality x(line, n)
  cross join lateral jsonb_populate_record(null::public.dish_ingredients, x.line) r
  order by x.n;
  return v_id;
end;
$$;

-- Its lines go with it; food logs keep their saved copy (2.7l).
create function public.admin_delete_dish(p_id bigint)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  delete from public.dishes d where d.id = p_id;
  if not found then
    raise exception 'This dish no longer exists' using errcode = 'P0002', hint = 'gone';
  end if;
end;
$$;

revoke execute on function public.dish_total(public.dish_ingredients[]) from public, anon;
revoke execute on function public.dish_total_allergens(public.dish_ingredients[], text) from public, anon;
revoke execute on function public.admin_list_dishes(text, text, bigint, int, int) from public, anon;
revoke execute on function public.admin_dish_lines(bigint) from public, anon;
revoke execute on function public.admin_dish_preview(jsonb) from public, anon;
revoke execute on function public.admin_save_dish(bigint, timestamptz, text, text, jsonb) from public, anon;
revoke execute on function public.admin_delete_dish(bigint) from public, anon;
-- dish_total and dish_total_allergens: needed by recommended_dishes() for every signed-in user.
grant execute on function public.dish_total(public.dish_ingredients[]) to authenticated;
grant execute on function public.dish_total_allergens(public.dish_ingredients[], text) to authenticated;
grant execute on function public.admin_list_dishes(text, text, bigint, int, int) to authenticated;
grant execute on function public.admin_dish_lines(bigint) to authenticated;
grant execute on function public.admin_dish_preview(jsonb) to authenticated;
grant execute on function public.admin_save_dish(bigint, timestamptz, text, text, jsonb) to authenticated;
grant execute on function public.admin_delete_dish(bigint) to authenticated;
