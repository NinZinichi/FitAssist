-- Step 2.6: Workouts in the app.
-- Decisions (Allen, 2026-12-18):
--   - Rest-day rule = a weekly limit. A week is Sunday to Saturday (Philippine dates, like the
--     mockup's calendar). A user may train on any day until "days per week" workouts are done that
--     week; the rest of that week is rest days. At 7 days/week there are no rest days.
--   - Only the routine that is next ("next_routine_day") of the user's own level and equipment can
--     be saved (the app only lets that one start).
--   - Workouts cannot be deleted by users (no delete feature). Deleting the account still removes them.
--   - No skipped sets: every saved set has at least 1 rep or 1 second.
-- 1) The workout log trigger now also checks the profile, the next routine and the weekly limit.
-- 2) save_workout(): saves the workout and all its sets together (all or nothing).
-- 3) Users can no longer delete their workout logs.

-- ---------------------------------------------------------------
-- 1) Workout log checks (runs before every new workout log, whichever way it is added)
-- ---------------------------------------------------------------
create or replace function public.workout_log_snapshot()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  r      record;
  p      record;
  v_week date;
  v_done int;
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

  -- Only the user's own next routine (same level and equipment as the profile).
  select pr.fitness_level, pr.equipment, pr.next_routine_day, pr.days_per_week into p
  from public.profiles pr where pr.id = new.user_id;
  if not found or p.fitness_level is null or p.equipment is null then
    raise exception 'Finish your fitness profile first' using errcode = 'check_violation';
  end if;
  if r.fitness_level <> p.fitness_level or r.equipment <> p.equipment
     or r.day_number <> p.next_routine_day then
    raise exception 'This is not your next routine' using errcode = 'check_violation';
  end if;

  -- Weekly limit (rest-day rule): at most "days per week" workouts from Sunday to Saturday.
  if p.days_per_week is not null then
    v_week := new.logged_date - extract(dow from new.logged_date)::int;   -- that week's Sunday
    select count(*) into v_done
    from public.workout_logs w
    where w.user_id = new.user_id and w.logged_date between v_week and v_week + 6;
    if v_done >= p.days_per_week then
      raise exception 'Weekly workout limit reached' using errcode = 'check_violation';
    end if;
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

revoke execute on function public.workout_log_snapshot() from public, anon, authenticated;

-- ---------------------------------------------------------------
-- 2) Save a finished workout with its sets, all or nothing.
-- Runs with the caller's own rights (security invoker): the safety rules (RLS) and the
-- log/set triggers above still apply, so a user can only save their own workout.
-- p_sets: [{"position": 1, "set_number": 1, "routine_exercise_id": 5, "actual_value": 10,
--           "dumbbell_kg": 5}, ...]   (dumbbell_kg only on dumbbell exercises)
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
  v_value     int;
  v_dumbbells numeric[];
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  if p_sets is null or jsonb_typeof(p_sets) <> 'array' or jsonb_array_length(p_sets) = 0 then
    raise exception 'A workout needs at least one set' using errcode = 'check_violation';
  end if;

  select pr.dumbbell_weights_kg into v_dumbbells from public.profiles pr where pr.id = v_uid;

  insert into public.workout_logs (user_id, routine_id, started_at, completed_at)
  values (v_uid, p_routine_id, p_started_at, p_completed_at)
  returning * into v_log;

  for v_set in select * from jsonb_array_elements(p_sets)
  loop
    select x.id, x.exercise_id, x.sets, e.uses_dumbbell into v_line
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
    if v_line.uses_dumbbell then
      if v_kg is null or not (v_kg = any (v_dumbbells)) then
        raise exception 'Pick one of your own dumbbells' using errcode = 'check_violation';
      end if;
    elsif v_kg is not null then
      raise exception 'Dumbbell weight is only for dumbbell exercises' using errcode = 'check_violation';
    end if;

    insert into public.workout_sets
      (workout_log_id, user_id, position, set_number, exercise_id, routine_exercise_id, actual_value, dumbbell_kg)
    values
      (v_log.id, v_uid, (v_set ->> 'position')::int, (v_set ->> 'set_number')::int,
       v_line.exercise_id, v_line.id, v_value, v_kg);
  end loop;

  return v_log;
end;
$$;

revoke execute on function public.save_workout(bigint, timestamptz, timestamptz, jsonb) from public, anon;
grant execute on function public.save_workout(bigint, timestamptz, timestamptz, jsonb) to authenticated;

-- ---------------------------------------------------------------
-- 3) No deleting workout logs (Allen, 2026-12-18). Account deletion still removes them
--    (the link to the account deletes them by itself).
-- ---------------------------------------------------------------
drop policy if exists "workout_logs: remove own" on public.workout_logs;
revoke delete on public.workout_logs from authenticated;
