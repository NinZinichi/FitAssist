-- A second workout on the same day says "already finished today" (as before) instead of
-- "rest day": the program has already moved on after the first one (2026-12-19).
-- Same function as 20261219090000_program_steps.sql, with that check first.

create or replace function public.workout_log_snapshot()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  r      record;
  p      record;
  v_plan smallint;
begin
  if new.completed_at > now() + interval '5 minutes' then
    raise exception 'Workout end time is in the future';
  end if;
  -- The Philippine day the workout was started (Allen, 2026-12-18).
  new.logged_date := (new.started_at at time zone 'Asia/Manila')::date;

  -- One workout per day (the unique index also stops it; this gives the same error first).
  if exists (select 1 from public.workout_logs w
             where w.user_id = new.user_id and w.logged_date = new.logged_date) then
    raise exception 'You already finished a workout today' using errcode = 'unique_violation';
  end if;

  select ro.fitness_level, ro.equipment, ro.day_number, ro.title into r
  from public.routines ro where ro.id = new.routine_id;
  if not found then
    raise exception 'Routine not found';
  end if;

  select pr.fitness_level, pr.equipment, pr.days_per_week, pr.program_day, pr.program_day_from into p
  from public.profiles pr where pr.id = new.user_id;
  if not found or p.fitness_level is null or p.equipment is null or p.days_per_week is null then
    raise exception 'Finish your fitness profile first' using errcode = 'check_violation';
  end if;
  if r.fitness_level <> p.fitness_level or r.equipment <> p.equipment then
    raise exception 'This routine is not in your program' using errcode = 'check_violation';
  end if;

  -- The days before program_day_from are rest steps.
  if p.program_day_from is not null and new.logged_date < p.program_day_from then
    raise exception 'This is a rest day' using errcode = 'check_violation';
  end if;

  select s.day_number into v_plan
  from public.workout_schedule s
  where s.fitness_level = p.fitness_level and s.days_per_week = p.days_per_week
    and s.weekday = p.program_day;
  if not found then
    raise exception 'No schedule for this plan' using errcode = 'check_violation';
  end if;
  if v_plan is null then
    raise exception 'This is a rest day' using errcode = 'check_violation';
  end if;
  if v_plan <> r.day_number then
    raise exception 'This is not the routine for this day' using errcode = 'check_violation';
  end if;

  new.program_day   := p.program_day;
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
