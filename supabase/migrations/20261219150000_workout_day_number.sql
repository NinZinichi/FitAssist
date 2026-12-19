-- Past workouts say "Day 2" (the workout-day number, as on My Program) instead of
-- "Routine 2" (Allen, 2026-12-19). The number depends on the level AND days per week of
-- that day, so each log keeps it as a snapshot: later changes never alter history.
-- Day N = how many workout days (not rest days) come up to and including the log's
-- program day in that day's schedule row.

alter table public.workout_logs add column workout_day smallint check (workout_day between 1 and 7);
comment on column public.workout_logs.workout_day is
  'Workout-day number shown as "Day N" (rest days not counted), as of that day';

-- Runs after workout_logs_snapshot (triggers of one kind run in name order), which has
-- already filled fitness_level and program_day.
create or replace function public.workout_log_day_number()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_days int;
begin
  select pr.days_per_week into v_days from public.profiles pr where pr.id = new.user_id;
  select count(*) into new.workout_day
  from public.workout_schedule s
  where s.fitness_level = new.fitness_level and s.days_per_week = v_days
    and s.weekday <= new.program_day and s.day_number is not null;
  if new.workout_day = 0 then
    new.workout_day := null;
  end if;
  return new;
end;
$$;
revoke execute on function public.workout_log_day_number() from public, anon, authenticated;

create trigger workout_logs_snapshot_day
  before insert on public.workout_logs
  for each row execute function public.workout_log_day_number();

-- Workouts saved before today: worked out with the days per week the user has now
-- (the only value known; it is the same as on the day for the workouts saved so far).
update public.workout_logs l set workout_day = (
  select nullif(count(*), 0)
  from public.workout_schedule s join public.profiles p on p.id = l.user_id
  where s.fitness_level = l.fitness_level and s.days_per_week = p.days_per_week
    and s.weekday <= l.program_day and s.day_number is not null)
where l.workout_day is null;
