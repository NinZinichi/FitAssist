-- Step 2.7e: meal and time eaten on food logs (Allen, 2026-12-19; replaces "no meal types").
--   meal       breakfast | lunch | dinner | snack. Required on new logs; logs made before this
--              step have none (no guessing) and can get one by editing.
--   eaten_time the Philippine clock time the food was eaten (minutes, no seconds). Starts at the
--              current time; the user can change it. Not later than now on today's date (2 minutes
--              of slack for a phone clock a little ahead). Old logs get the time they were logged.

alter table public.food_logs
  add column meal text check (meal in ('breakfast', 'lunch', 'dinner', 'snack')),
  add column eaten_time time(0);

update public.food_logs
set eaten_time = date_trunc('minute', created_at at time zone 'Asia/Manila')::time(0)
where eaten_time is null;

alter table public.food_logs alter column eaten_time set not null;

create index food_logs_user_date_time_idx on public.food_logs (user_id, logged_date, eaten_time);

grant insert (meal, eaten_time) on public.food_logs to authenticated;
grant update (meal, eaten_time) on public.food_logs to authenticated;

-- Same trigger as 20261219170000_meals.sql, plus the meal and time rules.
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
