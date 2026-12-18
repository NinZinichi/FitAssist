-- Step 2.6 (redo): the weekly workout schedule from Allen's table (2026-12-18).
-- Each level and "days per week" has a fixed plan for Monday to Sunday: a routine day or Rest.
-- Example: Intermediate, 3 days = Mon Routine 1, Wed Routine 2, Fri Routine 1, the rest are rest days.
-- The plan starts over every Monday. It is the same for bodyweight and dumbbells.
-- Decisions (Allen, 2026-12-18):
--   - A missed day is not made up later; each day shows what the table says.
--   - No training on rest days.
--   - A workout belongs to the Philippine day it was STARTED (a workout from 23:50 to 00:10 counts
--     for the first day). This replaces "the date of Workout Complete".
--   - Changing level or days per week applies from that day on; past workouts stay as they are.
-- 1) Table workout_schedule (rows are loaded from supabase/seed/workout_schedule.sql).
-- 2) The workout log check uses the schedule instead of the weekly limit and the routine counter.
-- 3) The routine counter (profiles.next_routine_day, 1 -> 2 -> 3 -> 1) is removed.

-- ---------------------------------------------------------------
-- 1) The weekly schedule
-- ---------------------------------------------------------------
create table public.workout_schedule (
  fitness_level text not null check (fitness_level in ('beginner', 'intermediate', 'advanced')),
  days_per_week smallint not null check (days_per_week between 3 and 7),
  weekday       smallint not null check (weekday between 1 and 7),       -- 1 = Monday ... 7 = Sunday
  day_number    smallint check (day_number between 1 and 7),             -- routine day; empty = rest day
  primary key (fitness_level, days_per_week, weekday)
);

comment on table public.workout_schedule is
  'Weekly plan per level and days per week (Allen''s table, 2026-12-18). day_number empty = rest day.';

alter table public.workout_schedule enable row level security;
create policy "workout_schedule: read" on public.workout_schedule for select to authenticated using (true);
create policy "workout_schedule: admin write" on public.workout_schedule for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
revoke all on public.workout_schedule from anon, authenticated;
grant select, insert, update, delete on public.workout_schedule to authenticated;

-- ---------------------------------------------------------------
-- 2) Workout log checks (runs before every new workout log, whichever way it is added)
-- ---------------------------------------------------------------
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

  select ro.fitness_level, ro.equipment, ro.day_number, ro.title into r
  from public.routines ro where ro.id = new.routine_id;
  if not found then
    raise exception 'Routine not found';
  end if;

  select pr.fitness_level, pr.equipment, pr.days_per_week into p
  from public.profiles pr where pr.id = new.user_id;
  if not found or p.fitness_level is null or p.equipment is null or p.days_per_week is null then
    raise exception 'Finish your fitness profile first' using errcode = 'check_violation';
  end if;
  if r.fitness_level <> p.fitness_level or r.equipment <> p.equipment then
    raise exception 'This routine is not in your program' using errcode = 'check_violation';
  end if;

  -- That day's plan in the schedule (1 = Monday ... 7 = Sunday).
  select s.day_number into v_plan
  from public.workout_schedule s
  where s.fitness_level = p.fitness_level and s.days_per_week = p.days_per_week
    and s.weekday = extract(isodow from new.logged_date)::int;
  if not found then
    raise exception 'No schedule for this plan' using errcode = 'check_violation';
  end if;
  if v_plan is null then
    raise exception 'This is a rest day' using errcode = 'check_violation';
  end if;
  if v_plan <> r.day_number then
    raise exception 'This is not the routine for this day' using errcode = 'check_violation';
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

comment on column public.workout_logs.logged_date is
  'Philippine date the workout was started (Allen, 2026-12-18)';

-- ---------------------------------------------------------------
-- 3) Remove the routine counter (the weekday schedule decides the routine now)
-- ---------------------------------------------------------------
drop trigger if exists workout_logs_advance_routine on public.workout_logs;
drop function if exists public.advance_routine_day();
drop trigger if exists profiles_reset_routine on public.profiles;
drop function if exists public.reset_routine_on_level_change();
alter table public.profiles drop column if exists next_routine_day;
