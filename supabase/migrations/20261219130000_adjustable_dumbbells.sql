-- Adjustable dumbbells (Allen, 2026-12-19; Job 2 of the dumbbell work).
-- A user with dumbbells picks one kind:
--   fixed      = the weights they own, as before (dumbbell_weights_kg)
--   adjustable = the plates they own: [{"kg": 2, "count": 4}, ...] (dumbbell_plates)
-- Only plates count, not the handle: dumbbell weight = 2 × (plates on one end).
-- The user has 2 handles: a 2-dumbbell exercise loads 4 ends, so each plate size can be
-- used pieces ÷ 4 times per end (pieces ÷ 2 with 1 dumbbell).
-- Each saved set keeps the plates on one end (plates_per_end), as of that day.

-- ---------------------------------------------------------------
-- 1) Profile: kind + plates
-- ---------------------------------------------------------------
alter table public.profiles
  add column dumbbell_kind   text check (dumbbell_kind in ('fixed', 'adjustable')),
  add column dumbbell_plates jsonb not null default '[]';

comment on column public.profiles.dumbbell_kind   is 'fixed or adjustable (null without dumbbells)';
comment on column public.profiles.dumbbell_plates is 'Adjustable dumbbells: plates owned, [{"kg": 2, "count": 4}, ...]';

-- Everyone who has dumbbells today has fixed ones.
update public.profiles set dumbbell_kind = 'fixed' where equipment = 'dumbbells';

-- A plate list: up to 10 sizes, each 0.25–50 kg (2 decimals), 1–40 pieces, no repeats.
create or replace function public.dumbbell_plates_ok(p_plates jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_plates is not null
     and jsonb_typeof(p_plates) = 'array'
     and jsonb_array_length(p_plates) <= 10
     and not exists (
       select 1 from jsonb_array_elements(p_plates) e
       where case
         when jsonb_typeof(e) = 'object'
          and coalesce(jsonb_typeof(e -> 'kg'), '') = 'number'
          and coalesce(jsonb_typeof(e -> 'count'), '') = 'number'
          and (select count(*) from jsonb_object_keys(e)) = 2
         then (e ->> 'kg')::numeric < 0.25 or (e ->> 'kg')::numeric > 50
           or (e ->> 'kg')::numeric * 100 <> trunc((e ->> 'kg')::numeric * 100)
           or (e ->> 'count')::numeric <> trunc((e ->> 'count')::numeric)
           or (e ->> 'count')::numeric < 1 or (e ->> 'count')::numeric > 40
         else true
       end)
     and (select count(distinct (e ->> 'kg')::numeric) from jsonb_array_elements(p_plates) e)
         = jsonb_array_length(p_plates);
$$;

-- Both dumbbells can be loaded: at least 4 pieces of one size (one on each end).
create or replace function public.dumbbell_plates_loadable(p_plates jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select public.dumbbell_plates_ok(p_plates)
     and exists (select 1 from jsonb_array_elements(p_plates) e where (e ->> 'count')::int >= 4);
$$;

-- The rules on profiles run these helpers, so signed-in users must be able to run them
-- (they only answer true/false for the list they are given; no data is read).
revoke execute on function public.dumbbell_plates_ok(jsonb)       from public, anon;
revoke execute on function public.dumbbell_plates_loadable(jsonb) from public, anon;
grant execute on function public.dumbbell_plates_ok(jsonb)       to authenticated;
grant execute on function public.dumbbell_plates_loadable(jsonb) to authenticated;

alter table public.profiles drop constraint profiles_dumbbells_need_weights_check;
alter table public.profiles
  add constraint profiles_dumbbell_plates_check check (public.dumbbell_plates_ok(dumbbell_plates)),
  add constraint profiles_dumbbell_kind_rules_check check (
    case
      when equipment = 'dumbbells' and dumbbell_kind = 'fixed'
        then cardinality(dumbbell_weights_kg) >= 1 and dumbbell_plates = '[]'::jsonb
      when equipment = 'dumbbells' and dumbbell_kind = 'adjustable'
        then cardinality(dumbbell_weights_kg) = 0 and public.dumbbell_plates_loadable(dumbbell_plates)
      when equipment = 'dumbbells' then false
      else dumbbell_kind is null
    end);

-- Users may change their own kind and plates (Profile > Fitness Level & Schedule).
grant update (dumbbell_kind, dumbbell_plates) on public.profiles to authenticated;

-- ---------------------------------------------------------------
-- 2) Sign-up saves the kind and plates too (two new answers at the end).
-- ---------------------------------------------------------------
drop function public.save_onboarding(text, date, numeric, numeric, numeric, text, text, numeric[], int, text, text[], text[], jsonb);

create or replace function public.save_onboarding(
  p_sex                 text,
  p_birthdate           date,
  p_height_cm           numeric,
  p_weight_kg           numeric,
  p_activity_factor     numeric,
  p_fitness_level       text,
  p_equipment           text,
  p_dumbbell_weights_kg numeric[],
  p_days_per_week       int,
  p_goal                text,
  p_pain_areas          text[],
  p_allergens           text[],
  p_other_allergies     jsonb,
  p_dumbbell_kind       text  default null,
  p_dumbbell_plates     jsonb default null
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid  uuid := (select auth.uid());
  v_kind text;
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  if p_sex is null or p_birthdate is null or p_height_cm is null or p_weight_kg is null
     or p_activity_factor is null or p_fitness_level is null or p_equipment is null
     or p_days_per_week is null or p_goal is null then
    raise exception 'Every onboarding answer is needed' using errcode = 'check_violation';
  end if;

  v_kind := case when p_equipment = 'dumbbells' then coalesce(p_dumbbell_kind, 'fixed') end;

  update public.profiles set
    sex                  = p_sex,
    birthdate            = p_birthdate,
    height_cm            = p_height_cm,
    activity_factor      = p_activity_factor,
    fitness_level        = p_fitness_level,
    equipment            = p_equipment,
    dumbbell_kind        = v_kind,
    dumbbell_weights_kg  = case when v_kind = 'fixed'
                                then coalesce(p_dumbbell_weights_kg, '{}') else '{}' end,
    dumbbell_plates      = case when v_kind = 'adjustable'
                                then coalesce(p_dumbbell_plates, '[]') else '[]' end,
    days_per_week        = p_days_per_week,
    goal                 = p_goal,
    onboarding_completed = true
  where id = v_uid;
  if not found then
    raise exception 'Profile not found';
  end if;

  -- Today's weight (Philippine date); a second save today replaces it.
  insert into public.body_weights (user_id, weight_kg)
  values (v_uid, p_weight_kg)
  on conflict (user_id, recorded_on) do update set weight_kg = excluded.weight_kg;

  perform public.save_conditions(p_pain_areas, p_allergens, p_other_allergies);
end;
$$;

revoke execute on function public.save_onboarding(text, date, numeric, numeric, numeric, text, text, numeric[], int, text, text[], text[], jsonb, text, jsonb) from public, anon;
grant execute on function public.save_onboarding(text, date, numeric, numeric, numeric, text, text, numeric[], int, text, text[], text[], jsonb, text, jsonb) to authenticated;

-- ---------------------------------------------------------------
-- 3) Saved sets keep the plates on one end.
-- ---------------------------------------------------------------
alter table public.workout_sets add column plates_per_end numeric(5,2)[];
comment on column public.workout_sets.plates_per_end is
  'Adjustable dumbbells: plates on one end of each dumbbell (weight = 2 × their sum)';

grant insert (plates_per_end) on public.workout_sets to authenticated;

-- Can these plates on one end be made from the user's plates, for this many dumbbells,
-- and do they give this weight?
create or replace function public.plates_fit(p_plates jsonb, p_dumbbells int, p_ends numeric[], p_kg numeric)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(cardinality(p_ends), 0) >= 1
     and p_kg is not null
     and 2 * (select sum(x) from unnest(p_ends) x) = p_kg
     and not exists (
       select 1
       from (select x, count(*) as n from unnest(p_ends) x group by x) u
       where u.n > coalesce((select max((e ->> 'count')::int) from jsonb_array_elements(p_plates) e
                             where (e ->> 'kg')::numeric = u.x), 0)
                   / (2 * greatest(coalesce(p_dumbbells, 1), 1))
     );
$$;
-- save_workout runs with the user's own rights, so users must be able to run this check
-- (it only answers true/false for what it is given; no data is read).
revoke execute on function public.plates_fit(jsonb, int, numeric[], numeric) from public, anon;
grant execute on function public.plates_fit(jsonb, int, numeric[], numeric) to authenticated;

-- The set copy (same as 20261219110000) plus: plates only on a dumbbell set, and they
-- must add up to the weight.
create or replace function public.workout_set_snapshot()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  re record;
  v_count smallint;
begin
  select e.name, e.uses_dumbbell, e.dumbbell_count into new.exercise_name, new.uses_dumbbell, v_count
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
  if new.plates_per_end is not null and (
       new.dumbbell_kg is null or cardinality(new.plates_per_end) = 0
       or 2 * (select sum(x) from unnest(new.plates_per_end) x) <> new.dumbbell_kg) then
    raise exception 'The plates must add up to the dumbbell weight';
  end if;
  new.dumbbell_count := case when new.dumbbell_kg is not null then v_count end;
  return new;
end;
$$;
revoke execute on function public.workout_set_snapshot() from public, anon, authenticated;

-- ---------------------------------------------------------------
-- 4) save_workout: fixed = one of your own weights (as before);
--    adjustable = a weight your plates can make, sent with the plates on one end.
-- p_sets: [{"position": 1, "set_number": 1, "routine_exercise_id": 5, "actual_value": 10,
--           "dumbbell_kg": 6.5, "plates_per_end": [2, 1.25]}, ...]
-- ---------------------------------------------------------------
create or replace function public.save_workout(
  p_routine_id   bigint,
  p_started_at   timestamptz,
  p_completed_at timestamptz,
  p_sets         jsonb
)
returns public.workout_logs
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid       uuid := (select auth.uid());
  v_log       public.workout_logs;
  v_set       jsonb;
  v_line      record;
  v_kg        numeric;
  v_ends      numeric[];
  v_value     int;
  v_kind      text;
  v_dumbbells numeric[];
  v_plates    jsonb;
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  if p_sets is null or jsonb_typeof(p_sets) <> 'array' or jsonb_array_length(p_sets) = 0 then
    raise exception 'A workout needs at least one set' using errcode = 'check_violation';
  end if;

  select pr.dumbbell_kind, pr.dumbbell_weights_kg, pr.dumbbell_plates
    into v_kind, v_dumbbells, v_plates
  from public.profiles pr where pr.id = v_uid;

  insert into public.workout_logs (user_id, routine_id, started_at, completed_at)
  values (v_uid, p_routine_id, p_started_at, p_completed_at)
  returning * into v_log;

  for v_set in select * from jsonb_array_elements(p_sets)
  loop
    select x.id, x.exercise_id, x.sets, e.uses_dumbbell, e.dumbbell_count into v_line
    from public.routine_exercises x
    join public.exercises e on e.id = x.exercise_id
    where x.id = (v_set ->> 'routine_exercise_id')::bigint and x.routine_id = p_routine_id;
    if not found then
      raise exception 'A set is not part of this routine' using errcode = 'check_violation';
    end if;
    if (v_set ->> 'set_number')::int > v_line.sets then
      raise exception 'Too many sets for an exercise' using errcode = 'check_violation';
    end if;

    v_value := (v_set ->> 'actual_value')::int;
    if v_value is null or v_value < 1 then
      raise exception 'Every set needs at least 1 rep or 1 second' using errcode = 'check_violation';
    end if;

    v_kg := (v_set ->> 'dumbbell_kg')::numeric;
    v_ends := null;
    if jsonb_typeof(v_set -> 'plates_per_end') = 'array' then
      v_ends := array(select x::numeric from jsonb_array_elements_text(v_set -> 'plates_per_end') x);
    end if;

    if v_line.uses_dumbbell then
      if v_kind = 'adjustable' then
        if not public.plates_fit(v_plates, v_line.dumbbell_count, v_ends, v_kg) then
          raise exception 'Pick a weight your plates can make' using errcode = 'check_violation';
        end if;
      else
        if v_kg is null or not (v_kg = any (v_dumbbells)) then
          raise exception 'Pick one of your own dumbbells' using errcode = 'check_violation';
        end if;
        v_ends := null;
      end if;
    elsif v_kg is not null or v_ends is not null then
      raise exception 'Dumbbell weight is only for dumbbell exercises' using errcode = 'check_violation';
    end if;

    insert into public.workout_sets
      (workout_log_id, user_id, position, set_number, exercise_id, routine_exercise_id,
       actual_value, dumbbell_kg, plates_per_end)
    values
      (v_log.id, v_uid, (v_set ->> 'position')::int, (v_set ->> 'set_number')::int,
       v_line.exercise_id, v_line.id, v_value, v_kg, v_ends);
  end loop;

  return v_log;
end;
$$;

revoke execute on function public.save_workout(bigint, timestamptz, timestamptz, jsonb) from public, anon;
grant execute on function public.save_workout(bigint, timestamptz, timestamptz, jsonb) to authenticated;
