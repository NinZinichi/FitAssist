-- How many dumbbells each dumbbell exercise uses: 1 or 2 (Allen, 2026-12-19; the coach's PDF
-- does not say, so this list was proposed and approved by Allen). Shown in the app as
-- "2 dumbbells · 5 kg" (the weight is always per dumbbell). Each saved set keeps a copy of the
-- count as of that day, so later edits never change history.

alter table public.exercises
  add column dumbbell_count smallint check (dumbbell_count in (1, 2));

update public.exercises set dumbbell_count = 1 where name in (
  'Dumbbell Goblet Squat', 'Dumbbell Sumo Squat', 'Dumbbell Overhead Triceps Extension',
  'Dumbbell Pullover', 'Weighted Crunch', 'Dumbbell Single-Leg Calf Raise',
  'Single-Arm Dumbbell Row', 'Concentration Curl');
update public.exercises set dumbbell_count = 2 where uses_dumbbell and dumbbell_count is null;

-- Dumbbell exercises always have a count; bodyweight exercises never do.
alter table public.exercises add constraint exercises_dumbbell_count_matches
  check ((uses_dumbbell and dumbbell_count is not null) or (not uses_dumbbell and dumbbell_count is null));

comment on column public.exercises.dumbbell_count is 'Dumbbells used at once: 1 or 2 (null for bodyweight)';

alter table public.workout_sets
  add column dumbbell_count smallint check (dumbbell_count in (1, 2));
comment on column public.workout_sets.dumbbell_count is 'Dumbbells used on this set, copied from the exercise that day';

-- Old dumbbell sets: copy today's count.
update public.workout_sets s set dumbbell_count = e.dumbbell_count
  from public.exercises e
 where e.id = s.exercise_id and s.dumbbell_kg is not null and s.dumbbell_count is null;

-- The set copy also keeps the dumbbell count (users cannot type it: no insert grant).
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
  new.dumbbell_count := case when new.dumbbell_kg is not null then v_count end;
  return new;
end;
$$;

revoke execute on function public.workout_set_snapshot() from public, anon, authenticated;
