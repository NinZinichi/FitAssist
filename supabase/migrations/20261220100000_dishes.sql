-- Step 2.7l: recommended meals (dishes) and logging a dish (Allen, 2026-12-20; SPEC section 5).
--   dishes            a meal on the "Recommended Meals" list (name, Filipino name)
--   dish_ingredients  its recipe: FNRI foods and grams. The recipe is ONE serving, so a serving's
--                     grams = the sum of the ingredient grams (nobody types it separately).
--   Nutrients and allergens of a dish are worked out from its ingredients (formula 6); nobody types them.
--   food_logs         a row now points to a food OR a dish. A dish row saves the dish's name, its
--                     values per 100 g and the grams of one serving as of that day (snapshot rule),
--                     and the servings eaten; grams = servings x serving grams.
-- Users can read dishes; only the admin can change them (later in the web admin).
-- The first 8 dishes: one FNRI food each at 100 g (FNRI's reference amount) until the dietitian
-- gives real serving sizes. They cover every listed allergy, so the allergy filter can be checked.

-- ---------------------------------------------------------------
-- 1) Tables
-- ---------------------------------------------------------------
create table public.dishes (
  id         bigint generated always as identity primary key,
  name       text not null unique check (char_length(trim(name)) between 1 and 150),
  alt_name   text check (char_length(trim(alt_name)) between 1 and 150),   -- Filipino name
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger dishes_set_updated_at
  before update on public.dishes
  for each row execute function public.set_updated_at();

create table public.dish_ingredients (
  dish_id bigint  not null references public.dishes (id) on delete cascade,
  -- a food used in a dish cannot be deleted until it is taken out of the dish (SPEC section 5)
  food_id bigint  not null references public.foods (id) on delete restrict,
  grams   numeric not null check (grams > 0 and grams <= 5000),
  primary key (dish_id, food_id)
);

create index dish_ingredients_food_idx on public.dish_ingredients (food_id);

alter table public.dishes enable row level security;
alter table public.dish_ingredients enable row level security;
create policy "dishes: read" on public.dishes for select to authenticated using (true);
create policy "dishes: admin write" on public.dishes for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "dish_ingredients: read" on public.dish_ingredients for select to authenticated using (true);
create policy "dish_ingredients: admin write" on public.dish_ingredients for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
revoke all on public.dishes, public.dish_ingredients from anon, authenticated;
grant select, insert, update, delete on public.dishes, public.dish_ingredients to authenticated;

-- ---------------------------------------------------------------
-- 2) A dish's values per 100 g (the sum of its ingredients, formula 6, divided by its grams)
--    and the grams of one serving. Fiber, sugars and sodium stay empty when any ingredient has
--    no value (missing FNRI values are never counted as 0).
-- ---------------------------------------------------------------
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
  select sum(i.grams),
         sum(f.energy_kcal * i.grams) / sum(i.grams),
         sum(f.protein_g   * i.grams) / sum(i.grams),
         sum(f.fat_g       * i.grams) / sum(i.grams),
         sum(f.carbs_g     * i.grams) / sum(i.grams),
         case when count(f.fiber_g)  = count(*) then sum(f.fiber_g   * i.grams) / sum(i.grams) end,
         case when count(f.sugars_g) = count(*) then sum(f.sugars_g  * i.grams) / sum(i.grams) end,
         case when count(f.sodium_mg) = count(*) then sum(f.sodium_mg * i.grams) / sum(i.grams) end
  from public.dish_ingredients i
  join public.foods f on f.id = i.food_id
  where i.dish_id = p_dish
  having count(*) > 0;
$$;

-- A dish's allergens from its ingredients: "contains" if any ingredient contains it,
-- otherwise "may_contain" if any ingredient may contain it. In the app's list order.
create or replace function public.dish_allergen_codes(p_dish bigint, p_certainty text)
returns text[]
language sql
stable
security invoker
set search_path = ''
as $$
  with t as (
    select a.allergen,
           case when bool_or(a.certainty = 'contains') then 'contains' else 'may_contain' end as certainty
    from public.dish_ingredients i
    join public.food_allergens a on a.food_id = i.food_id
    where i.dish_id = p_dish
    group by a.allergen
  )
  select coalesce(array_agg(t.allergen order by g.sort_order), '{}')
  from t join public.allergens g on g.code = t.allergen
  where t.certainty = p_certainty;
$$;

-- ---------------------------------------------------------------
-- 3) Recommended meals for the caller: every dish with none of their listed allergies
--    (Contains or May contain) and none of their foods to avoid ("Others" allergies).
--    The app keeps the ones whose one serving fits today's calories left.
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
         v.fiber_per_100, v.sugars_per_100, v.sodium_per_100,
         public.dish_allergen_codes(d.id, 'contains'),
         public.dish_allergen_codes(d.id, 'may_contain')
  from public.dishes d
  cross join lateral public.dish_values(d.id) v
  where not exists (
          select 1
          from public.dish_ingredients i
          join public.food_allergens a on a.food_id = i.food_id
          join public.user_allergies u on u.allergen = a.allergen
          where i.dish_id = d.id and u.user_id = (select auth.uid()))
    and not exists (
          select 1
          from public.dish_ingredients i
          join public.user_avoided_foods x on x.food_id = i.food_id
          where i.dish_id = d.id and x.user_id = (select auth.uid()))
  order by coalesce(d.alt_name, d.name), d.id;
$$;

revoke execute on function public.dish_values(bigint) from public, anon;
grant execute on function public.dish_values(bigint) to authenticated;
revoke execute on function public.dish_allergen_codes(bigint, text) from public, anon;
grant execute on function public.dish_allergen_codes(bigint, text) to authenticated;
revoke execute on function public.recommended_dishes() from public, anon;
grant execute on function public.recommended_dishes() to authenticated;

-- ---------------------------------------------------------------
-- 4) Food log rows for a dish
-- ---------------------------------------------------------------
alter table public.food_logs
  add column dish_id            bigint references public.dishes (id) on delete set null,  -- empty if the dish is deleted later
  add column servings           numeric check (servings >= 0.5 and servings <= 10 and servings * 2 = floor(servings * 2)),
  add column serving_grams_used numeric check (serving_grams_used > 0),
  add constraint food_logs_food_or_dish check (food_id is null or dish_id is null);

create index food_logs_dish_idx on public.food_logs (dish_id);

grant insert (dish_id, servings) on public.food_logs to authenticated;
grant update (servings) on public.food_logs to authenticated;   -- edits change the amount, not the dish

-- Same trigger as 20261219200000_food_log_meal_time.sql, plus dishes.
create or replace function public.food_log_snapshot()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  food_changed boolean;
  is_dish      boolean;
  first_day    date;
begin
  if new.logged_date > public.ph_today() then
    raise exception 'Cannot log food for a future date';
  end if;

  -- Meal (step 2.7e): required on new logs; once set it cannot be taken away.
  if tg_op = 'INSERT' and new.meal is null then
    raise exception 'Pick a meal: breakfast, lunch, dinner or snack';
  end if;
  if tg_op = 'UPDATE' and old.meal is not null and new.meal is null then
    raise exception 'Pick a meal: breakfast, lunch, dinner or snack';
  end if;

  -- Time eaten (step 2.7e): now if not sent; never later than now.
  if new.eaten_time is null then
    new.eaten_time := date_trunc('minute', now() at time zone 'Asia/Manila')::time(0);
  end if;
  new.eaten_time := date_trunc('minute', current_date + new.eaten_time)::time(0);
  if (tg_op = 'INSERT' or new.logged_date is distinct from old.logged_date
      or new.eaten_time is distinct from old.eaten_time)
     and new.logged_date + new.eaten_time > (now() at time zone 'Asia/Manila') + interval '2 minutes' then
    raise exception 'Cannot log food for a later time';
  end if;

  if tg_op = 'INSERT' or new.logged_date is distinct from old.logged_date then
    select (p.created_at at time zone 'Asia/Manila')::date into first_day
    from public.profiles p where p.id = new.user_id;
    if first_day is not null and new.logged_date < first_day then
      raise exception 'Cannot log food before the day you signed up';
    end if;
  end if;

  -- A new log names exactly one: a food or a dish.
  if tg_op = 'INSERT' then
    if new.food_id is null and new.dish_id is null then
      raise exception 'Pick a food to log';
    end if;
    if new.food_id is not null and new.dish_id is not null then
      raise exception 'Log a food or a dish, not both';
    end if;
  end if;

  -- A dish log (now, or from before the dish was deleted) is counted in servings.
  is_dish := new.dish_id is not null or new.serving_grams_used is not null;

  if is_dish then
    if new.cups is not null then
      raise exception 'A dish is logged in servings, not cups';
    end if;
    if new.servings is null then
      raise exception 'Enter how many servings';
    end if;
    if tg_op = 'INSERT' then
      -- copy the dish's name and values as of today
      select d.name, d.alt_name, v.kcal_per_100, v.protein_per_100, v.fat_per_100, v.carbs_per_100,
             v.fiber_per_100, v.sugars_per_100, v.sodium_per_100, v.serving_grams
        into new.food_name, new.food_alt_name, new.kcal_per_100, new.protein_per_100, new.fat_per_100,
             new.carbs_per_100, new.fiber_per_100, new.sugars_per_100, new.sodium_per_100, new.serving_grams_used
      from public.dishes d
      cross join lateral public.dish_values(d.id) v
      where d.id = new.dish_id;
      if not found then
        raise exception 'Dish not found';
      end if;
      new.cup_grams_used := null;
    end if;
    -- formula 6 on the saved serving: grams = servings x grams of one serving
    new.grams := new.servings * new.serving_grams_used;
    return new;
  end if;

  if new.servings is not null then
    raise exception 'Servings are only for dishes; enter grams';
  end if;

  -- New log, or a different food: copy that food's values now.
  -- (food_id becoming empty because the food was deleted keeps the old copies.)
  food_changed := new.food_id is not null and (tg_op = 'INSERT' or new.food_id is distinct from old.food_id);
  if food_changed then
    select f.name, f.alt_name, f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams
      into new.food_name, new.food_alt_name, new.kcal_per_100, new.protein_per_100, new.fat_per_100,
           new.carbs_per_100, new.fiber_per_100, new.sugars_per_100, new.sodium_per_100, new.cup_grams_used
    from public.foods f where f.id = new.food_id;
    if not found then
      raise exception 'Food not found';
    end if;
  end if;

  if new.cups is not null then
    if tg_op = 'INSERT' or food_changed or new.cups is distinct from old.cups then
      -- entered in cups: work out the grams (formula 8)
      if new.cup_grams_used is null then
        raise exception 'This food cannot be logged in cups; enter grams';
      end if;
      new.grams := new.cups * new.cup_grams_used;
    elsif new.grams is distinct from old.grams then
      -- the user changed the grams instead: the log is now in grams
      new.cups := null;
    end if;
  end if;
  return new;
end;
$$;

revoke execute on function public.food_log_snapshot() from public, anon, authenticated;

-- ---------------------------------------------------------------
-- 5) The first 8 recommended meals (Allen, 2026-12-20): one FNRI food each, 100 g = 1 serving.
--    Between them they cover every listed allergy:
--      R077 seafood · R051 eggs · R012 dairy · R031 peanuts (may contain) · R005 soy / gluten ·
--      R097 eggs + seafood · R011 and R052 none.
--    "de lata" / "canned": the FNRI values are for the canned product.
-- ---------------------------------------------------------------
with d (fct_id, name, alt_name) as (values
  ('R011', 'Rice gruel with chicken',             'Arroz caldo'),
  ('R052', 'Pork afritada, canned',               'Apritadang baboy, de lata'),
  ('R077', 'Mung bean soup with shrimp',          'Ginisang munggo na may hipon'),
  ('R051', 'Pork adobo with egg, canned',         'Adobong baboy na may itlog, de lata'),
  ('R012', 'Rice porridge with chocolate & milk', 'Champorado, may gatas'),
  ('R031', 'Beef kare-kare, canned',              'Kare-kareng baka, de lata'),
  ('R005', 'Steamed bun, pork filling',           'Siopao, baboy'),
  ('R097', 'Anchovy fry omelet with malunggay',   'Dulong omelet')
),
ins as (
  insert into public.dishes (name, alt_name)
  select d.name, d.alt_name from d
  returning id, name
)
insert into public.dish_ingredients (dish_id, food_id, grams)
select ins.id, f.id, 100
from ins
join d on d.name = ins.name
join public.foods f on f.fct_id = d.fct_id;
