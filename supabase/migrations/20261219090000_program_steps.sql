-- Step 2.6 (redo 2): skipped workout days wait (Allen, 2026-12-19).
-- Each row of the schedule table (level + days per week) is now read as 7 steps in order,
-- Day 1 ... Day 7, repeating; workout_schedule.weekday is the step number (1-7).
--   - A workout day waits until it is done: skip Day 3 and tomorrow is still Day 3.
--   - A rest day passes by itself (one calendar day each); no training on it.
--   - The program starts again at Day 1 after a change of fitness level or days per week,
--     and at sign-up; Day 1 waits too. Changing equipment keeps the place.
-- The profile keeps where the user is:
--   program_day       the next step (1-7)
--   program_day_from  the first Philippine date that step can happen (null = any day);
--                     the days before it are the rest steps in between.
-- Users cannot change these two columns (no update grant); only the database does.

alter table public.profiles
  add column program_day smallint not null default 1 check (program_day between 1 and 7),
  add column program_day_from date;

alter table public.workout_logs
  add column program_day smallint check (program_day between 1 and 7);

comment on column public.profiles.program_day is 'Next step of the 7-step program (Allen, 2026-12-19)';
comment on column public.profiles.program_day_from is 'First Philippine date the next step can happen; earlier days are rest steps';
comment on column public.workout_logs.program_day is 'Program step (Day 1-7) this workout was';

-- ---------------------------------------------------------------
-- Next step after doing step p_step on p_date: the following step; rest steps take one
-- calendar day each. Returns the step and the first date it can happen.
-- ---------------------------------------------------------------
create or replace function public.program_next(p_level text, p_days smallint, p_step smallint, p_date date,
                                               out next_step smallint, out next_from date)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_plan smallint;
  i int := 0;
begin
  next_step := p_step;
  next_from := p_date;
  loop
    next_step := next_step % 7 + 1;
    next_from := next_from + 1;
    select s.day_number into v_plan from public.workout_schedule s
    where s.fitness_level = p_level and s.days_per_week = p_days and s.weekday = next_step;
    exit when v_plan is not null;
    i := i + 1;
    exit when i >= 7;   -- a row with no workout day (cannot happen with the real table)
  end loop;
end;
$$;

revoke execute on function public.program_next(text, smallint, smallint, date) from public, anon, authenticated;

-- ---------------------------------------------------------------
-- New level or days per week (or the first answers at sign-up): start again at Day 1, today.
-- ---------------------------------------------------------------
create or replace function public.program_restart()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.fitness_level is distinct from old.fitness_level
     or new.days_per_week is distinct from old.days_per_week then
    new.program_day := 1;
    new.program_day_from := public.ph_today();
  end if;
  return new;
end;
$$;

revoke execute on function public.program_restart() from public, anon, authenticated;

create trigger profiles_program_restart
  before update of fitness_level, days_per_week on public.profiles
  for each row execute function public.program_restart();

-- ---------------------------------------------------------------
-- Workout log check: the workout must be the user's current step, on or after the day it
-- can happen. Replaces the weekday check from 20261218170000.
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

-- After a workout is saved: move the profile to the next step. Runs as the database owner
-- because users cannot write program_day themselves.
create or replace function public.program_advance()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  p  record;
  nx record;
begin
  select pr.fitness_level, pr.days_per_week into p from public.profiles pr where pr.id = new.user_id;
  select * into nx from public.program_next(p.fitness_level, p.days_per_week, new.program_day, new.logged_date);
  update public.profiles
     set program_day = nx.next_step, program_day_from = nx.next_from
   where id = new.user_id;
  return new;
end;
$$;

revoke execute on function public.program_advance() from public, anon, authenticated;

create trigger workout_logs_program_advance
  after insert on public.workout_logs
  for each row execute function public.program_advance();

-- ---------------------------------------------------------------
-- Existing data. Old workouts were planned by weekday (Monday = 1), so their step is that
-- weekday. Accounts with a workout continue after their latest one; others start at Day 1.
-- ---------------------------------------------------------------
update public.workout_logs set program_day = extract(isodow from logged_date)::smallint
where program_day is null;

update public.profiles p
   set program_day = x.next_step, program_day_from = x.next_from
  from (select last.user_id, nx.next_step, nx.next_from
          from (select distinct on (l.user_id) l.user_id, l.program_day, l.logged_date
                  from public.workout_logs l
                 order by l.user_id, l.logged_date desc) last
          join public.profiles q on q.id = last.user_id
         cross join lateral public.program_next(q.fitness_level, q.days_per_week,
                                                last.program_day, last.logged_date) nx
         where q.fitness_level is not null and q.days_per_week is not null) x
 where x.user_id = p.id;

alter table public.workout_logs alter column program_day set not null;
