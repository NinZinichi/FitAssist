-- Step 1.6: workouts library (exercises, 12 coach routines) and an empty pain-rules table.
-- The routines are loaded from supabase/seed/workouts.sql (copied from Workout-Alternatives-FitAssist.pdf).

-- ---------------------------------------------------------------
-- 1) Exercises
-- ---------------------------------------------------------------
create table public.exercises (
  id            bigint generated always as identity primary key,
  name          text not null unique check (char_length(trim(name)) between 1 and 80),
  uses_dumbbell boolean not null default false,   -- shows the dumbbell weight picker
  instructions  text check (char_length(instructions) <= 2000),   -- empty until provided
  image_path    text,                                             -- empty until provided
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create trigger exercises_set_updated_at
  before update on public.exercises
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------
-- 2) Routines: one per level + equipment + day (Beginner 1, Intermediate 2, Advanced 3 → 12)
-- ---------------------------------------------------------------
create table public.routines (
  id            bigint generated always as identity primary key,
  fitness_level text not null check (fitness_level in ('beginner', 'intermediate', 'advanced')),
  equipment     text not null check (equipment in ('bodyweight', 'dumbbells')),
  day_number    smallint not null check (day_number between 1 and 7),
  title         text check (char_length(trim(title)) between 1 and 80),  -- coach's day title, e.g. "Legs, Shoulders, Biceps, and Abs"
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (fitness_level, equipment, day_number)
);

create trigger routines_set_updated_at
  before update on public.routines
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------
-- 3) Exercises in a routine, in order.
-- Target: "8-10" → min 8, max 10; "12" → 12, 12; "30-45 seconds" → unit seconds;
-- "12 each leg" → per_side 'leg'. Muscle group is as the coach wrote it on that line.
-- ---------------------------------------------------------------
create table public.routine_exercises (
  id           bigint generated always as identity primary key,
  routine_id   bigint   not null references public.routines (id) on delete cascade,
  position     smallint not null check (position >= 1),
  exercise_id  bigint   not null references public.exercises (id),   -- can't delete an exercise still in a routine
  muscle_group text     not null check (muscle_group in ('Legs', 'Calves', 'Back', 'Chest', 'Shoulders', 'Biceps', 'Triceps', 'Abs')),
  sets         smallint not null check (sets between 1 and 10),
  target_min   smallint not null check (target_min >= 1),
  target_max   smallint not null,
  unit         text     not null check (unit in ('reps', 'seconds')),
  per_side     text     check (per_side in ('leg', 'side', 'arm')),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (routine_id, position),
  check (target_max >= target_min)
);

create index routine_exercises_exercise_idx on public.routine_exercises (exercise_id);

create trigger routine_exercises_set_updated_at
  before update on public.routine_exercises
  for each row execute function public.set_updated_at();

-- A bodyweight routine can't contain an exercise that needs a dumbbell.
create or replace function public.check_routine_exercise_equipment()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (
    select 1
    from public.routines r, public.exercises e
    where r.id = new.routine_id and e.id = new.exercise_id
      and r.equipment = 'bodyweight' and e.uses_dumbbell
  ) then
    raise exception 'A bodyweight routine cannot contain a dumbbell exercise';
  end if;
  return new;
end;
$$;

create trigger routine_exercises_check_equipment
  before insert or update on public.routine_exercises
  for each row execute function public.check_routine_exercise_equipment();

revoke execute on function public.check_routine_exercise_equipment() from public, anon, authenticated;

-- ---------------------------------------------------------------
-- 4) Pain rules: per exercise and pain area → allow / replace / remove.
-- Empty until our team writes the rules (SPEC section 4).
-- ---------------------------------------------------------------
create table public.pain_rules (
  id                      bigint generated always as identity primary key,
  exercise_id             bigint not null references public.exercises (id) on delete cascade,
  pain_area               text   not null references public.pain_areas (code),
  action                  text   not null check (action in ('allow', 'replace', 'remove')),
  replacement_exercise_id bigint references public.exercises (id),
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now(),
  unique (exercise_id, pain_area),
  check ((action = 'replace') = (replacement_exercise_id is not null)),   -- a replacement only for "replace"
  check (replacement_exercise_id is distinct from exercise_id)
);

create index pain_rules_replacement_idx on public.pain_rules (replacement_exercise_id);

create trigger pain_rules_set_updated_at
  before update on public.pain_rules
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------
-- Safety rules: everyone signed in can read; only the admin can change.
-- ---------------------------------------------------------------
alter table public.exercises         enable row level security;
alter table public.routines          enable row level security;
alter table public.routine_exercises enable row level security;
alter table public.pain_rules        enable row level security;

create policy "exercises: read" on public.exercises for select to authenticated using (true);
create policy "exercises: admin write" on public.exercises for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "routines: read" on public.routines for select to authenticated using (true);
create policy "routines: admin write" on public.routines for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "routine_exercises: read" on public.routine_exercises for select to authenticated using (true);
create policy "routine_exercises: admin write" on public.routine_exercises for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "pain_rules: read" on public.pain_rules for select to authenticated using (true);
create policy "pain_rules: admin write" on public.pain_rules for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));

revoke all on public.exercises, public.routines, public.routine_exercises, public.pain_rules from anon, authenticated;
grant select, insert, update, delete on public.exercises, public.routines, public.routine_exercises, public.pain_rules to authenticated;
