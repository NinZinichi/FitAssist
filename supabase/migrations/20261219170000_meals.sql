-- Step 2.7: Meals (food log in the app). SPEC section 5, formulas 6 and 8.
-- The food log table, its snapshot trigger and rice cups exist since step 1.8. This adds:
--   1) search_foods(): food search for signed-in users, ranked, at most 30, with per-100 g values
--   2) recent_foods(): the user's last 10 different foods logged (for the empty search box)
--   3) edits change only the amount and the date (not the food); no date before the sign-up day
--   4) cups in quarter steps (¼, ½, ¾, 1 ...)

-- ---------------------------------------------------------------
-- 1) Food search (Allen, 2026-12-19): at least 2 letters; matches the English or Filipino name
-- anywhere; names that START with the text come first, then names with a word that starts with it,
-- then the rest; A-Z inside each group; at most 30 results.
-- Runs as the caller (foods are readable by every signed-in user through RLS).
-- ---------------------------------------------------------------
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
    select replace(replace(replace(trim(p_query), '\', '\\'), '%', '\%'), '_', '\_') as t
    where char_length(trim(coalesce(p_query, ''))) between 2 and 60
  )
  select f.id, f.fct_id, f.name, f.alt_name, f.food_group,
         f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams
  from public.foods f, q
  where f.name ilike '%' || q.t || '%' or f.alt_name ilike '%' || q.t || '%'
  order by
    case
      when f.name ilike q.t || '%' or f.alt_name ilike q.t || '%' then 0
      when ' ' || regexp_replace(f.name, '[^[:alnum:]]+', ' ', 'g') ilike '% ' || q.t || '%'
        or ' ' || regexp_replace(coalesce(f.alt_name, ''), '[^[:alnum:]]+', ' ', 'g') ilike '% ' || q.t || '%' then 1
      else 2
    end,
    f.name, f.alt_name nulls first, f.id
  limit 30;
$$;

revoke execute on function public.search_foods(text) from public, anon;
grant execute on function public.search_foods(text) to authenticated;

-- ---------------------------------------------------------------
-- 2) Recent foods: the caller's last 10 different foods logged, newest first.
-- Foods deleted since then are left out (they can no longer be logged).
-- ---------------------------------------------------------------
create or replace function public.recent_foods()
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
  select f.id, f.fct_id, f.name, f.alt_name, f.food_group,
         f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams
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

-- ---------------------------------------------------------------
-- 3) Edits change only the amount (grams or cups) and the date (Allen, 2026-12-19).
-- To use a different food the user deletes the log and adds a new one, so a log's copied
-- values always belong to the food it was made with.
-- ---------------------------------------------------------------
revoke update (food_id) on public.food_logs from authenticated;

-- Same trigger as step 1.8 + rice cups, plus: no date before the day the account was made
-- (Philippine date of the profile's creation).
create or replace function public.food_log_snapshot()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  food_changed boolean;
  first_day    date;
begin
  if new.logged_date > public.ph_today() then
    raise exception 'Cannot log food for a future date';
  end if;

  if tg_op = 'INSERT' or new.logged_date is distinct from old.logged_date then
    select (p.created_at at time zone 'Asia/Manila')::date into first_day
    from public.profiles p where p.id = new.user_id;
    if first_day is not null and new.logged_date < first_day then
      raise exception 'Cannot log food before the day you signed up';
    end if;
  end if;

  if tg_op = 'INSERT' and new.food_id is null then
    raise exception 'Pick a food to log';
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
-- 4) Cups in quarter steps (the app offers ¼ cup steps; 0.25 to 20 cups).
-- ---------------------------------------------------------------
alter table public.food_logs
  add constraint food_logs_cups_quarter check (cups is null or cups * 4 = trunc(cups * 4));
