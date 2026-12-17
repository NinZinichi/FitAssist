-- Step 1.8: food logs, workout logs (with sets), routine position, daily targets.
-- Snapshots (CLAUDE.md rule 3): every log keeps the values as of that day; later edits of
-- foods, routines, exercises or the profile never change old logs or old days' targets.
-- All math follows SPEC section 6b. Values are stored exact; the app rounds when showing.

-- ---------------------------------------------------------------
-- 1) Food logs (formula 6: value per 100 g × grams ÷ 100)
-- The app sends food_id, grams and (optionally) logged_date. The database copies the food's
-- name and per-100 g values at that moment; totals are worked out from those copies.
-- Rice in cups: not yet (cup weights pending).
-- ---------------------------------------------------------------
create table public.food_logs (
  id               bigint generated always as identity primary key,
  user_id          uuid not null default auth.uid() references auth.users (id) on delete cascade,
  logged_date      date not null default public.ph_today(),
  food_id          bigint references public.foods (id) on delete set null,  -- empty if the food is deleted later
  grams            numeric not null check (grams > 0 and grams <= 5000),
  -- copies of the food at logging time
  food_name        text not null,
  food_alt_name    text,
  kcal_per_100     numeric not null,
  protein_per_100  numeric not null,
  fat_per_100      numeric not null,
  carbs_per_100    numeric not null,
  fiber_per_100    numeric,
  sugars_per_100   numeric,
  sodium_per_100   numeric,
  -- totals for the grams eaten
  energy_kcal      numeric generated always as (kcal_per_100    * grams / 100) stored,
  protein_g        numeric generated always as (protein_per_100 * grams / 100) stored,
  fat_g            numeric generated always as (fat_per_100     * grams / 100) stored,
  carbs_g          numeric generated always as (carbs_per_100   * grams / 100) stored,
  fiber_g          numeric generated always as (fiber_per_100   * grams / 100) stored,
  sugars_g         numeric generated always as (sugars_per_100  * grams / 100) stored,
  sodium_mg        numeric generated always as (sodium_per_100  * grams / 100) stored,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create index food_logs_user_date_idx on public.food_logs (user_id, logged_date);
create index food_logs_food_idx on public.food_logs (food_id);

create or replace function public.food_log_snapshot()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.logged_date > public.ph_today() then
    raise exception 'Cannot log food for a future date';
  end if;

  if tg_op = 'INSERT' and new.food_id is null then
    raise exception 'Pick a food to log';
  end if;

  -- New log, or the user picked a different food: copy that food's values now.
  -- (food_id becoming empty because the food was deleted keeps the old copies.)
  if new.food_id is not null and (tg_op = 'INSERT' or new.food_id is distinct from old.food_id) then
    select f.name, f.alt_name, f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg
      into new.food_name, new.food_alt_name, new.kcal_per_100, new.protein_per_100, new.fat_per_100,
           new.carbs_per_100, new.fiber_per_100, new.sugars_per_100, new.sodium_per_100
    from public.foods f where f.id = new.food_id;
    if not found then
      raise exception 'Food not found';
    end if;
  end if;
  return new;
end;
$$;

create trigger food_logs_snapshot
  before insert or update on public.food_logs
  for each row execute function public.food_log_snapshot();

create trigger food_logs_set_updated_at
  before update on public.food_logs
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------
-- 2) Routine position: which routine day comes next.
-- Changing fitness level restarts at Routine 1; changing equipment keeps the position.
-- ---------------------------------------------------------------
alter table public.profiles
  add column next_routine_day smallint not null default 1 check (next_routine_day between 1 and 7);

create or replace function public.reset_routine_on_level_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.fitness_level is distinct from old.fitness_level then
    new.next_routine_day := 1;
  end if;
  return new;
end;
$$;

create trigger profiles_reset_routine
  before update of fitness_level on public.profiles
  for each row execute function public.reset_routine_on_level_change();

-- ---------------------------------------------------------------
-- 3) Workout logs: one completed workout per day (formula 7: MET × kg × hours).
-- Hours = real time from the first set to "Workout Complete" (decided 2026-12-17),
-- counted up to 3 hours at most for calories (decided 2026-12-17). Real times are kept.
-- The app sends routine_id, started_at, completed_at. The database fills the rest.
-- ---------------------------------------------------------------
create table public.workout_logs (
  id               bigint generated always as identity primary key,
  user_id          uuid not null default auth.uid() references auth.users (id) on delete cascade,
  logged_date      date not null,                      -- Philippine date of completed_at
  routine_id       bigint references public.routines (id) on delete set null,
  -- copies of the routine at that time
  fitness_level    text not null,
  equipment        text not null,
  day_number       smallint not null,
  routine_title    text,
  started_at       timestamptz not null,
  completed_at     timestamptz not null,
  weight_kg        numeric not null,                   -- latest weight as of that day
  met              numeric not null,                   -- 3.0 bodyweight, 3.5 dumbbells
  hours_counted    numeric generated always as
                     (least(extract(epoch from (completed_at - started_at)) / 3600, 3)) stored,
  calories_burned  numeric generated always as
                     (met * weight_kg * least(extract(epoch from (completed_at - started_at)) / 3600, 3)) stored,
  created_at       timestamptz not null default now(),
  unique (user_id, logged_date),                      -- one completed workout per day
  unique (id, user_id),                               -- lets sets check they belong to the same user
  check (completed_at >= started_at)
);

create index workout_logs_routine_idx on public.workout_logs (routine_id);

create or replace function public.workout_log_snapshot()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  r record;
begin
  if new.completed_at > now() + interval '5 minutes' then
    raise exception 'Workout end time is in the future';
  end if;
  new.logged_date := (new.completed_at at time zone 'Asia/Manila')::date;

  select ro.fitness_level, ro.equipment, ro.day_number, ro.title into r
  from public.routines ro where ro.id = new.routine_id;
  if not found then
    raise exception 'Routine not found';
  end if;
  new.fitness_level := r.fitness_level;
  new.equipment     := r.equipment;
  new.day_number    := r.day_number;
  new.routine_title := r.title;
  new.met           := case r.equipment when 'dumbbells' then 3.5 else 3.0 end;

  select bw.weight_kg into new.weight_kg
  from public.body_weights bw
  where bw.user_id = new.user_id and bw.recorded_on <= new.logged_date
  order by bw.recorded_on desc
  limit 1;
  if new.weight_kg is null then
    raise exception 'No body weight saved on or before this day';
  end if;
  return new;
end;
$$;

create trigger workout_logs_snapshot
  before insert on public.workout_logs
  for each row execute function public.workout_log_snapshot();

-- After a workout: move to the next routine day (1 → 2 → 3 → 1 ...), if still on that level.
create or replace function public.advance_routine_day()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  days int;
begin
  select count(*) into days from public.routines
  where fitness_level = new.fitness_level and equipment = new.equipment;
  if days > 0 then
    update public.profiles
    set next_routine_day = (new.day_number % days) + 1
    where id = new.user_id and fitness_level = new.fitness_level;
  end if;
  return new;
end;
$$;

create trigger workout_logs_advance_routine
  after insert on public.workout_logs
  for each row execute function public.advance_routine_day();

-- ---------------------------------------------------------------
-- 4) Workout sets: each set done, with copies of the exercise name and target.
-- ---------------------------------------------------------------
create table public.workout_sets (
  id                  bigint generated always as identity primary key,
  workout_log_id      bigint   not null,
  user_id             uuid     not null default auth.uid() references auth.users (id) on delete cascade,
  position            smallint not null check (position >= 1),      -- exercise order that session (can be reordered)
  set_number          smallint not null check (set_number between 1 and 10),
  exercise_id         bigint references public.exercises (id) on delete set null,
  routine_exercise_id bigint references public.routine_exercises (id) on delete set null,
  -- copies at that time
  exercise_name       text     not null,
  uses_dumbbell       boolean  not null,
  unit                text     not null check (unit in ('reps', 'seconds')),
  target_min          smallint,
  target_max          smallint,
  per_side            text,
  -- what the user did
  actual_value        smallint not null check (actual_value between 0 and 3600),  -- reps or seconds
  dumbbell_kg         numeric(5,2) check (dumbbell_kg > 0),
  created_at          timestamptz not null default now(),
  unique (workout_log_id, position, set_number),
  foreign key (workout_log_id, user_id) references public.workout_logs (id, user_id) on delete cascade
);

create index workout_sets_user_idx on public.workout_sets (user_id);
create index workout_sets_exercise_idx on public.workout_sets (exercise_id);
create index workout_sets_routine_exercise_idx on public.workout_sets (routine_exercise_id);

create or replace function public.workout_set_snapshot()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  re record;
begin
  select e.name, e.uses_dumbbell into new.exercise_name, new.uses_dumbbell
  from public.exercises e where e.id = new.exercise_id;
  if not found then
    raise exception 'Exercise not found';
  end if;

  if new.routine_exercise_id is not null then
    select x.unit, x.target_min, x.target_max, x.per_side into re
    from public.routine_exercises x where x.id = new.routine_exercise_id;
    if not found then
      raise exception 'Routine line not found';
    end if;
    new.unit := re.unit;
    new.target_min := re.target_min;
    new.target_max := re.target_max;
    new.per_side := re.per_side;
  else
    new.unit := coalesce(new.unit, 'reps');
    new.target_min := null;
    new.target_max := null;
    new.per_side := null;
  end if;

  if new.dumbbell_kg is not null and not new.uses_dumbbell then
    raise exception 'Dumbbell weight is only for dumbbell exercises';
  end if;
  return new;
end;
$$;

create trigger workout_sets_snapshot
  before insert on public.workout_sets
  for each row execute function public.workout_set_snapshot();

-- ---------------------------------------------------------------
-- 5) Daily targets (formulas 2–5), one row per user per day, with the inputs used.
-- Made the first time the user opens the app that day (ensure_daily_target).
-- If weight or profile changes that same day, today's row is worked out again.
-- Past days never change. Pending nutritionist-dietitian approval (SPEC section 6).
-- ---------------------------------------------------------------
create table public.daily_targets (
  user_id          uuid    not null references auth.users (id) on delete cascade,
  target_date      date    not null,
  -- inputs as of that day
  weight_kg        numeric not null,
  height_cm        numeric not null,
  age              smallint not null,
  sex              text    not null,
  activity_factor  numeric not null,
  goal             text    not null,
  bmi              numeric not null,
  -- results
  bmr              numeric not null,
  tdee             numeric not null,
  goal_adjustment  numeric not null,   -- −500 / +250 / 0 (0 for fat loss when BMI < 18.5)
  calories         numeric not null,
  protein_per_kg   numeric not null,
  protein_g        numeric not null,
  fat_g            numeric not null,
  carbs_g          numeric not null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  primary key (user_id, target_date)
);

create trigger daily_targets_set_updated_at
  before update on public.daily_targets
  for each row execute function public.set_updated_at();

-- Works out one user's target for one day. p_create = false: only refresh a row that exists.
-- Does nothing if the profile is missing sex, birthdate, height, activity level, goal or a weight.
create or replace function public.compute_daily_target(p_user uuid, p_date date, p_create boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  p       record;
  v_w     numeric;
  v_age   int;
  v_bmi   numeric;
  v_bmr   numeric;
  v_tdee  numeric;
  v_adj   numeric;
  v_kcal  numeric;
  v_gkg   numeric;
  v_prot  numeric;
  v_fat   numeric;
  v_carbs numeric;
begin
  if not p_create and not exists (
    select 1 from public.daily_targets where user_id = p_user and target_date = p_date
  ) then
    return;
  end if;

  select * into p from public.profiles where id = p_user;
  if not found or p.sex is null or p.birthdate is null or p.height_cm is null
     or p.activity_factor is null or p.goal is null then
    return;
  end if;

  select bw.weight_kg into v_w from public.body_weights bw
  where bw.user_id = p_user and bw.recorded_on <= p_date
  order by bw.recorded_on desc limit 1;
  if v_w is null then
    return;
  end if;

  v_age  := extract(year from age(p_date, p.birthdate));                        -- full years
  v_bmi  := round(v_w / ((p.height_cm / 100.0) ^ 2), 1);                         -- formula 1
  v_bmr  := 10 * v_w + 6.25 * p.height_cm - 5 * v_age
            + case p.sex when 'male' then 5 else -161 end;                       -- formula 2
  v_tdee := v_bmr * p.activity_factor;                                           -- formula 3
  v_adj  := case p.goal
              when 'fat_loss'    then case when v_bmi < 18.5 then 0 else -500 end
              when 'muscle_gain' then 250
              else 0
            end;
  v_kcal := greatest(v_tdee + v_adj, v_bmr);                                     -- formula 4, never below BMR
  v_gkg  := case p.goal
              when 'fat_loss'    then 1.6
              when 'muscle_gain' then 1.6
              when 'endurance'   then 1.4
              else 1.2
            end;
  v_prot  := v_gkg * v_w;                                                        -- formula 5
  v_fat   := v_kcal * 0.25 / 9;
  v_carbs := (v_kcal - v_prot * 4 - v_fat * 9) / 4;

  insert into public.daily_targets as t (
    user_id, target_date, weight_kg, height_cm, age, sex, activity_factor, goal, bmi,
    bmr, tdee, goal_adjustment, calories, protein_per_kg, protein_g, fat_g, carbs_g)
  values (
    p_user, p_date, v_w, p.height_cm, v_age, p.sex, p.activity_factor, p.goal, v_bmi,
    v_bmr, v_tdee, v_adj, v_kcal, v_gkg, v_prot, v_fat, v_carbs)
  on conflict (user_id, target_date) do update set
    weight_kg = excluded.weight_kg, height_cm = excluded.height_cm, age = excluded.age,
    sex = excluded.sex, activity_factor = excluded.activity_factor, goal = excluded.goal,
    bmi = excluded.bmi, bmr = excluded.bmr, tdee = excluded.tdee,
    goal_adjustment = excluded.goal_adjustment, calories = excluded.calories,
    protein_per_kg = excluded.protein_per_kg, protein_g = excluded.protein_g,
    fat_g = excluded.fat_g, carbs_g = excluded.carbs_g;
end;
$$;

revoke execute on function public.compute_daily_target(uuid, date, boolean) from public, anon, authenticated;

-- Called by the app when it opens: makes today's target if missing, then returns it.
create or replace function public.ensure_daily_target()
returns setof public.daily_targets
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    return;
  end if;
  perform public.compute_daily_target((select auth.uid()), public.ph_today(), true);
  return query
    select * from public.daily_targets
    where user_id = (select auth.uid()) and target_date = public.ph_today();
end;
$$;

revoke execute on function public.ensure_daily_target() from public, anon;
grant execute on function public.ensure_daily_target() to authenticated;

-- Same-day changes: refresh today's row (if it exists) when the profile or a weight changes.
create or replace function public.refresh_today_target_from_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.compute_daily_target(new.id, public.ph_today(), false);
  return null;
end;
$$;

create trigger profiles_refresh_today_target
  after update of sex, birthdate, height_cm, activity_factor, goal on public.profiles
  for each row execute function public.refresh_today_target_from_profile();

create or replace function public.refresh_today_target_from_weight()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.compute_daily_target(coalesce(new.user_id, old.user_id), public.ph_today(), false);
  return null;
end;
$$;

create trigger body_weights_refresh_today_target
  after insert or update or delete on public.body_weights
  for each row execute function public.refresh_today_target_from_weight();

revoke execute on function public.food_log_snapshot()                  from public, anon, authenticated;
revoke execute on function public.reset_routine_on_level_change()      from public, anon, authenticated;
revoke execute on function public.workout_log_snapshot()               from public, anon, authenticated;
revoke execute on function public.advance_routine_day()                from public, anon, authenticated;
revoke execute on function public.workout_set_snapshot()               from public, anon, authenticated;
revoke execute on function public.refresh_today_target_from_profile()  from public, anon, authenticated;
revoke execute on function public.refresh_today_target_from_weight()   from public, anon, authenticated;

-- ---------------------------------------------------------------
-- Safety rules: users see and change only their own logs; the admin can read all.
-- Copied values and totals can't be typed in by users (column grants below).
-- ---------------------------------------------------------------
alter table public.food_logs     enable row level security;
alter table public.workout_logs  enable row level security;
alter table public.workout_sets  enable row level security;
alter table public.daily_targets enable row level security;

create policy "food_logs: read own or admin" on public.food_logs for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));
create policy "food_logs: add own" on public.food_logs for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "food_logs: edit own" on public.food_logs for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "food_logs: remove own" on public.food_logs for delete to authenticated
  using (user_id = (select auth.uid()));

create policy "workout_logs: read own or admin" on public.workout_logs for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));
create policy "workout_logs: add own" on public.workout_logs for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "workout_logs: remove own" on public.workout_logs for delete to authenticated
  using (user_id = (select auth.uid()));

create policy "workout_sets: read own or admin" on public.workout_sets for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));
create policy "workout_sets: add own" on public.workout_sets for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy "daily_targets: read own or admin" on public.daily_targets for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));
-- No write policies: targets are only made by the database functions above.

revoke all on public.food_logs, public.workout_logs, public.workout_sets, public.daily_targets from anon, authenticated;

grant select, delete on public.food_logs to authenticated;
grant insert (user_id, logged_date, food_id, grams) on public.food_logs to authenticated;
grant update (logged_date, food_id, grams) on public.food_logs to authenticated;

grant select, delete on public.workout_logs to authenticated;
grant insert (user_id, routine_id, started_at, completed_at) on public.workout_logs to authenticated;

grant select on public.workout_sets to authenticated;
grant insert (workout_log_id, user_id, position, set_number, exercise_id, routine_exercise_id,
              unit, actual_value, dumbbell_kg) on public.workout_sets to authenticated;

grant select on public.daily_targets to authenticated;
