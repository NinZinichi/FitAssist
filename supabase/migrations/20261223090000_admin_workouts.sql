-- Step 3.5: Web Admin, Workouts page: exercises, routines and the safety filter (Allen's choices, 2026-12-22).
-- 1) exercises, routines: who added it, limits, rest between sets. The 12 starting routines work like new ones.
-- 2) workout_schedule: for each level + equipment + days per week, which ROUTINE is on each of the 7 days
--    (empty = rest day). Every plan always keeps exactly "days per week" workout days.
-- 3) pain_rules: the safety filter; a replacement has its own target.
-- 4) A user's real workout (days + safety filter) is worked out in one place, program_lines() and
--    program_schedule(). The phone and the AI coach read it with my_program(); saving uses it too.
-- 5) start_workout() keeps a copy of the routine as the user starts it, so an admin's edit or delete during a
--    workout never spoils it. The copy moves to the workout log. Old logs are not touched.
-- 6) The page's functions. They run with the caller's own rights and refuse anyone who is not an admin.

-- ---------------------------------------------------------------
-- 1) Exercises and routines
-- ---------------------------------------------------------------
create unique index exercises_same_name_uq on public.exercises (lower(trim(name)));

-- added_by is empty for the starting ones, and when that admin's account was deleted.
alter table public.exercises
  add column added_by uuid references auth.users (id) on delete set null,
  add column starting_one boolean not null default false;
alter table public.routines
  add column added_by uuid references auth.users (id) on delete set null,
  add column starting_one boolean not null default false,
  add column rest_seconds smallint not null default 30 check (rest_seconds between 10 and 300);
create index exercises_added_by_idx on public.exercises (added_by) where added_by is not null;
create index routines_added_by_idx on public.routines (added_by) where added_by is not null;
update public.exercises set starting_one = true;
update public.routines set starting_one = true;

create function public.workout_set_added_by()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Written by the database, never by the page (same as dishes, 3.4).
  if current_user = 'authenticated' then
    if tg_op = 'UPDATE' then
      new.added_by := old.added_by;
      new.starting_one := old.starting_one;
    else
      new.added_by := auth.uid();
      new.starting_one := false;
    end if;
  end if;
  return new;
end;
$$;
revoke execute on function public.workout_set_added_by() from public, anon, authenticated;
create trigger exercises_set_added_by before insert or update on public.exercises
  for each row execute function public.workout_set_added_by();
create trigger routines_set_added_by before insert or update on public.routines
  for each row execute function public.workout_set_added_by();

-- day_number is only the routine's number now ("Routine 2"), given by the database; the days are in the schedule.
alter table public.routines drop constraint routines_day_number_check;
alter table public.routines add constraint routines_day_number_check check (day_number >= 1);
comment on column public.routines.day_number is 'Routine number within its level + equipment; the days are in workout_schedule';
alter table public.routines add constraint routines_id_plan_key unique (id, fitness_level, equipment);

-- Limits (300 reps = the phone's own limit). "Each leg / side / arm" is for reps only.
alter table public.routine_exercises
  add constraint routine_exercises_once unique (routine_id, exercise_id),
  add constraint routine_exercises_target_limit check (target_max <= case unit when 'seconds' then 600 else 300 end),
  add constraint routine_exercises_side_reps check (per_side is null or unit = 'reps');

-- The exercise is locked while it is checked, so two admins saving at the same time cannot get around it.
create or replace function public.check_routine_exercise_equipment()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_dumbbell boolean;
begin
  select e.uses_dumbbell into v_dumbbell from public.exercises e where e.id = new.exercise_id for share;
  if v_dumbbell and exists (select 1 from public.routines r where r.id = new.routine_id and r.equipment = 'bodyweight') then
    raise exception 'A bodyweight routine cannot contain a dumbbell exercise' using errcode = 'P0001', hint = 'dumbbell';
  end if;
  return new;
end;
$$;

create function public.check_routine_equipment()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.equipment = 'bodyweight' and exists (
       select 1 from public.routine_exercises x join public.exercises e on e.id = x.exercise_id
       where x.routine_id = new.id and e.uses_dumbbell) then
    raise exception 'A bodyweight routine cannot contain a dumbbell exercise' using errcode = 'P0001', hint = 'dumbbell';
  end if;
  return new;
end;
$$;
revoke execute on function public.check_routine_equipment() from public, anon, authenticated;
create constraint trigger routines_check_equipment
  after update of equipment on public.routines deferrable initially deferred
  for each row execute function public.check_routine_equipment();

-- ---------------------------------------------------------------
-- 3) Safety filter (pain_rules)
-- ---------------------------------------------------------------
alter table public.pain_rules
  add column target_min smallint,
  add column target_max smallint,
  add column unit       text check (unit in ('reps', 'seconds')),
  add column per_side   text check (per_side in ('leg', 'side', 'arm')),
  add constraint pain_rules_target check (
    case when action = 'replace'
      then num_nulls(target_min, target_max, unit) = 0 and target_min >= 1 and target_max >= target_min
           and target_max <= case unit when 'seconds' then 600 else 300 end
           and (per_side is null or unit = 'reps')
      else num_nonnulls(target_min, target_max, unit, per_side) = 0 end);
comment on table public.pain_rules is
  'Safety filter: what a user with a pain area gets instead of an exercise. The sets stay; a replacement has its own target.';

create function public.check_pain_rule_equipment()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_from boolean; v_to boolean;
begin
  if new.replacement_exercise_id is null then return new; end if;
  select e.uses_dumbbell into v_from from public.exercises e where e.id = new.exercise_id for share;
  select e.uses_dumbbell into v_to from public.exercises e where e.id = new.replacement_exercise_id for share;
  if v_to and not v_from then
    raise exception 'A bodyweight exercise cannot be replaced by a dumbbell exercise' using errcode = 'P0001', hint = 'rule_dumbbell';
  end if;
  return new;
end;
$$;
revoke execute on function public.check_pain_rule_equipment() from public, anon, authenticated;
create trigger pain_rules_check_equipment before insert or update on public.pain_rules
  for each row execute function public.check_pain_rule_equipment();

-- An exercise changed between bodyweight and dumbbell: its routines and safety rules must still be right.
create function public.check_exercise_equipment()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.uses_dumbbell and exists (
       select 1 from public.routine_exercises x join public.routines r on r.id = x.routine_id
       where x.exercise_id = new.id and r.equipment = 'bodyweight') then
    raise exception 'A bodyweight routine uses this exercise' using errcode = 'P0001', hint = 'in_bodyweight';
  end if;
  if exists (
       select 1 from public.pain_rules p
       join public.exercises a on a.id = p.exercise_id
       join public.exercises b on b.id = p.replacement_exercise_id
       where new.id in (a.id, b.id) and b.uses_dumbbell and not a.uses_dumbbell) then
    raise exception 'A bodyweight exercise cannot be replaced by a dumbbell exercise' using errcode = 'P0001', hint = 'rule_dumbbell';
  end if;
  return new;
end;
$$;
revoke execute on function public.check_exercise_equipment() from public, anon, authenticated;
-- at the end, so an exercise and its rules can change together
create constraint trigger exercises_check_equipment
  after update of uses_dumbbell on public.exercises deferrable initially deferred
  for each row when (old.uses_dumbbell is distinct from new.uses_dumbbell)
  execute function public.check_exercise_equipment();

-- ---------------------------------------------------------------
-- 2) Schedule: per equipment, and by routine instead of routine number. The days stay exactly the same.
-- ---------------------------------------------------------------
alter table public.workout_schedule
  add column equipment  text check (equipment in ('bodyweight', 'dumbbells')),
  add column routine_id bigint;
alter table public.workout_schedule drop constraint workout_schedule_pkey;
update public.workout_schedule set equipment = 'bodyweight';
insert into public.workout_schedule (fitness_level, days_per_week, weekday, day_number, equipment)
  select fitness_level, days_per_week, weekday, day_number, 'dumbbells' from public.workout_schedule;
update public.workout_schedule s set routine_id = r.id
from public.routines r
where r.fitness_level = s.fitness_level and r.equipment = s.equipment and r.day_number = s.day_number;
do $$
begin
  if exists (select 1 from public.workout_schedule where day_number is not null and routine_id is null) then
    raise exception 'A planned routine is missing';
  end if;
end;
$$;
alter table public.workout_schedule
  drop column day_number,
  alter column equipment set not null,
  add primary key (fitness_level, equipment, days_per_week, weekday),
  -- the routine must have the same level and equipment; a routine with days cannot be deleted
  add constraint workout_schedule_routine_fkey foreign key (routine_id, fitness_level, equipment)
    references public.routines (id, fitness_level, equipment);
create index workout_schedule_routine_idx on public.workout_schedule (routine_id);
comment on table public.workout_schedule is
  'The 7 program days of each plan (level + equipment + days per week). weekday = Day 1-7; routine_id empty = rest day.';

create function public.check_schedule()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  bad record;
begin
  select s.days_per_week as plan, count(*) as days, count(s.routine_id) as workouts into bad
  from public.workout_schedule s
  group by s.fitness_level, s.equipment, s.days_per_week
  having count(*) <> 7 or count(s.routine_id) <> s.days_per_week
  limit 1;
  if found then
    raise exception 'The %-day plan would have % workout days', bad.plan, bad.workouts using errcode = 'P0001', hint = 'days';
  end if;
  return null;
end;
$$;
revoke execute on function public.check_schedule() from public, anon, authenticated;
create trigger workout_schedule_check after insert or update or delete on public.workout_schedule
  for each statement execute function public.check_schedule();

-- ---------------------------------------------------------------
-- 4) A user's real workout
-- ---------------------------------------------------------------
-- A routine's lines for one user after the safety filter. what: same / replaced / removed.
-- The strictest rule of the user's pain areas wins: remove, then replace. A replacement that is itself not safe
-- for the user, needs a dumbbell in a bodyweight routine, or is already in the routine is not used (= removed).
create function public.program_lines(p_user uuid, p_routine bigint)
returns table (
  line_id bigint, line_position smallint, exercise_id bigint, name text, uses_dumbbell boolean, dumbbell_count smallint,
  muscle_group text, sets smallint, target_min smallint, target_max smallint, unit text, per_side text,
  what text, original_name text, pain_areas text[]
)
language sql
stable
set search_path = ''
as $$
  with pains as (
    select u.pain_area, a.name, a.sort_order
    from public.user_pain_areas u join public.pain_areas a on a.code = u.pain_area
    where u.user_id = p_user
  ),
  base as (
    select x.*, e.name as ex_name, e.uses_dumbbell as ex_dumbbell, e.dumbbell_count as ex_count, r.equipment,
      (select array_agg(p.name order by p.sort_order) from public.pain_rules k join pains p on p.pain_area = k.pain_area
        where k.exercise_id = x.exercise_id and k.action = 'remove') as removed_for,
      (select array_agg(p.name order by p.sort_order) from public.pain_rules k join pains p on p.pain_area = k.pain_area
        where k.exercise_id = x.exercise_id and k.action = 'replace') as replaced_for
    from public.routine_exercises x
    join public.exercises e on e.id = x.exercise_id
    join public.routines r on r.id = x.routine_id
    where x.routine_id = p_routine
  ),
  picked as (
    select b.*, n.id as new_id, n.name as new_name, n.uses_dumbbell as new_dumbbell, n.dumbbell_count as new_count,
           n.target_min as new_min, n.target_max as new_max, n.unit as new_unit, n.per_side as new_side,
           row_number() over (partition by n.id order by b.position) as nth
    from base b
    left join lateral (
      select e.id, e.name, e.uses_dumbbell, e.dumbbell_count, k.target_min, k.target_max, k.unit, k.per_side
      from public.pain_rules k
      join pains p on p.pain_area = k.pain_area
      join public.exercises e on e.id = k.replacement_exercise_id
      where k.exercise_id = b.exercise_id and k.action = 'replace' and b.removed_for is null
        and not (b.equipment = 'bodyweight' and e.uses_dumbbell)
        and not exists (select 1 from base o where o.exercise_id = e.id)
        and not exists (select 1 from public.pain_rules z join pains q on q.pain_area = z.pain_area
                        where z.exercise_id = e.id and z.action <> 'allow')
      order by p.sort_order
      limit 1) n on true
  ),
  done as (
    select p.*, case when p.removed_for is null and p.replaced_for is null then 'same'
                     when p.new_id is not null and p.nth = 1 then 'replaced'
                     else 'removed' end as result
    from picked p
  )
  select d.id, d.position,
         case d.result when 'replaced' then d.new_id else d.exercise_id end,
         case d.result when 'replaced' then d.new_name else d.ex_name end,
         case d.result when 'replaced' then d.new_dumbbell else d.ex_dumbbell end,
         case d.result when 'replaced' then d.new_count else d.ex_count end,
         d.muscle_group, d.sets,
         case d.result when 'replaced' then d.new_min else d.target_min end,
         case d.result when 'replaced' then d.new_max else d.target_max end,
         case d.result when 'replaced' then d.new_unit else d.unit end,
         case d.result when 'replaced' then d.new_side else d.per_side end,
         d.result, d.ex_name, coalesce(d.removed_for, d.replaced_for, '{}')
  from done d
  order by d.position;
$$;

-- The user's 7 program days. A routine with nothing left after the safety filter counts as a rest day.
create function public.program_schedule(p_user uuid)
returns table (step smallint, routine_id bigint)
language sql
stable
set search_path = ''
as $$
  with days as (
    select s.weekday, s.routine_id
    from public.profiles p
    join public.workout_schedule s on s.fitness_level = p.fitness_level and s.equipment = p.equipment
                                  and s.days_per_week = p.days_per_week
    where p.id = p_user
  ),
  usable as materialized (
    select r.routine_id from (select distinct d.routine_id from days d where d.routine_id is not null) r
    where exists (select 1 from public.program_lines(p_user, r.routine_id) l where l.what <> 'removed')
  )
  select d.weekday, u.routine_id from days d left join usable u on u.routine_id = d.routine_id order by d.weekday;
$$;

-- Next step after p_step on p_date: rest steps take one calendar day each.
drop function public.program_next(text, smallint, smallint, date);
create function public.program_next(p_user uuid, p_step smallint, p_date date, out next_step smallint, out next_from date)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_days smallint[];
begin
  select array_agg(s.step) into v_days from public.program_schedule(p_user) s where s.routine_id is not null;
  next_step := p_step;
  next_from := p_date;
  for i in 1..7 loop
    next_step := next_step % 7 + 1;
    next_from := next_from + 1;
    exit when next_step = any (v_days);
  end loop;
end;
$$;

-- The user's current day can turn into a rest day (an admin changed the days, or the safety filter leaves
-- nothing). Then it passes by itself like every rest day.
create function public.program_settle(p_user uuid)
returns void
language plpgsql
set search_path = ''
as $$
declare
  p record; nx record;
begin
  select pr.program_day, pr.program_day_from into p from public.profiles pr where pr.id = p_user;
  if exists (select 1 from public.program_schedule(p_user) s where s.step = p.program_day and s.routine_id is null)
     and exists (select 1 from public.program_schedule(p_user) s where s.routine_id is not null) then
    select * into nx from public.program_next(p_user, p.program_day, greatest(p.program_day_from, public.ph_today()));
    update public.profiles set program_day = nx.next_step, program_day_from = nx.next_from where id = p_user;
  end if;
end;
$$;

create or replace function public.program_advance()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  nx record;
begin
  select * into nx from public.program_next(new.user_id, new.program_day, new.logged_date);
  update public.profiles set program_day = nx.next_step, program_day_from = nx.next_from where id = new.user_id;
  delete from public.workout_starts s where s.user_id = new.user_id;
  return new;
end;
$$;

-- ---------------------------------------------------------------
-- 5) The routine as the user started it
-- ---------------------------------------------------------------
create table public.workout_starts (
  user_id       uuid primary key references auth.users (id) on delete cascade,
  routine_id    bigint not null,          -- no link: the routine may be deleted during the workout
  fitness_level text not null,
  equipment     text not null,
  days_per_week smallint not null,
  day_number    smallint not null,
  routine_title text,
  program_day   smallint not null,
  workout_day   smallint not null,
  lines         jsonb not null,
  started_at    timestamptz not null default now()
);
comment on table public.workout_starts is
  'The workout a user has started: a copy of the routine as they see it, kept until the workout is saved or another one is started.';
alter table public.workout_starts enable row level security;
create policy "workout_starts: read own" on public.workout_starts for select to authenticated
  using (user_id = (select auth.uid()));
revoke all on public.workout_starts from anon, authenticated;
grant select on public.workout_starts to authenticated;

-- The same copy, kept with the finished workout.
alter table public.workout_logs add column routine_copy jsonb;
comment on column public.workout_logs.routine_copy is 'The routine lines as the user started them (empty on workouts from before 2026-12-23)';

-- A user's lines (without the removed ones) as the phone gets them.
create function public.program_lines_json(p_user uuid, p_routine bigint)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', l.line_id, 'position', l.line_position, 'exercise_id', l.exercise_id, 'name', l.name,
    'uses_dumbbell', l.uses_dumbbell, 'dumbbell_count', l.dumbbell_count, 'muscle_group', l.muscle_group,
    'sets', l.sets, 'target_min', l.target_min, 'target_max', l.target_max, 'unit', l.unit, 'per_side', l.per_side,
    'replaces', case l.what when 'replaced' then l.original_name end, 'pain_areas', to_jsonb(l.pain_areas))
    order by l.line_position), '[]')
  from public.program_lines(p_user, p_routine) l where l.what <> 'removed';
$$;

-- May this user do this routine on this day? Gives what the log keeps, or refuses with the reason.
create function public.workout_check(p_user uuid, p_routine bigint, p_date date)
returns public.workout_starts
language plpgsql
set search_path = ''
as $$
declare
  p record; r record; v_plan bigint; v public.workout_starts;
begin
  if exists (select 1 from public.workout_logs w where w.user_id = p_user and w.logged_date = p_date) then
    raise exception 'You already finished a workout today' using errcode = 'unique_violation';
  end if;
  select ro.fitness_level, ro.equipment, ro.day_number, ro.title into r from public.routines ro where ro.id = p_routine;
  if not found then
    raise exception 'Routine not found' using errcode = 'P0002';
  end if;
  perform public.program_settle(p_user);
  select pr.fitness_level, pr.equipment, pr.days_per_week, pr.program_day, pr.program_day_from into p
  from public.profiles pr where pr.id = p_user;
  if not found or p.fitness_level is null or p.equipment is null or p.days_per_week is null then
    raise exception 'Finish your fitness profile first' using errcode = 'check_violation';
  end if;
  if r.fitness_level <> p.fitness_level or r.equipment <> p.equipment then
    raise exception 'This routine is not in your program' using errcode = 'check_violation';
  end if;
  -- The days before program_day_from are rest steps.
  if p.program_day_from is not null and p_date < p.program_day_from then
    raise exception 'This is a rest day' using errcode = 'check_violation';
  end if;
  select s.routine_id into v_plan from public.program_schedule(p_user) s where s.step = p.program_day;
  if not found then
    raise exception 'No schedule for this plan' using errcode = 'check_violation';
  end if;
  if v_plan is null then
    raise exception 'This is a rest day' using errcode = 'check_violation';
  end if;
  if v_plan <> p_routine then
    raise exception 'This is not the routine for this day' using errcode = 'check_violation';
  end if;

  v.user_id := p_user;               v.routine_id := p_routine;
  v.fitness_level := r.fitness_level; v.equipment := r.equipment;
  v.days_per_week := p.days_per_week; v.day_number := r.day_number;
  v.routine_title := r.title;         v.program_day := p.program_day;
  select count(*) into v.workout_day from public.program_schedule(p_user) s
    where s.step <= p.program_day and s.routine_id is not null;
  v.lines := public.program_lines_json(p_user, p_routine);
  v.started_at := now();
  return v;
end;
$$;

-- Start: checks the day and keeps the copy. Returns the lines, so the phone can see whether they are the ones shown.
create function public.start_workout(p_routine_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v     public.workout_starts;
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  v := public.workout_check(v_uid, p_routine_id, public.ph_today());
  delete from public.workout_starts s where s.user_id = v_uid;
  insert into public.workout_starts select (v).*;
  return v.lines;
end;
$$;

-- Workout log checks. A workout that was started (start_workout) is checked against its copy; the user's own new
-- level, equipment or days per week still ends it, as before.
create or replace function public.workout_log_snapshot()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.workout_starts;
begin
  if new.completed_at > now() + interval '5 minutes' then
    raise exception 'Workout end time is in the future';
  end if;
  -- The Philippine day the workout was started (Allen, 2026-12-18).
  new.logged_date := (new.started_at at time zone 'Asia/Manila')::date;
  if exists (select 1 from public.workout_logs w where w.user_id = new.user_id and w.logged_date = new.logged_date) then
    raise exception 'You already finished a workout today' using errcode = 'unique_violation';
  end if;

  select s.* into v
  from public.workout_starts s
  join public.profiles p on p.id = s.user_id and p.fitness_level = s.fitness_level and p.equipment = s.equipment
                        and p.days_per_week = s.days_per_week
  where s.user_id = new.user_id and s.routine_id = new.routine_id;
  if not found then
    v := public.workout_check(new.user_id, new.routine_id, new.logged_date);
  end if;
  if not exists (select 1 from public.routines r where r.id = new.routine_id) then
    new.routine_id := null;   -- deleted during the workout
  end if;

  new.program_day   := v.program_day;
  new.workout_day   := v.workout_day;
  new.fitness_level := v.fitness_level;
  new.equipment     := v.equipment;
  new.day_number    := v.day_number;
  new.routine_title := v.routine_title;
  new.routine_copy  := v.lines;
  new.met           := case v.equipment when 'dumbbells' then 3.5 else 3.0 end;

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
drop trigger workout_logs_snapshot_day on public.workout_logs;
drop function public.workout_log_day_number();

-- A new level or days per week starts again at Day 1; a workout that was started before it is no longer valid.
create or replace function public.program_restart()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.fitness_level is distinct from old.fitness_level
     or new.days_per_week is distinct from old.days_per_week then
    new.program_day := 1;
    new.program_day_from := public.ph_today();
    delete from public.workout_starts s where s.user_id = new.id;
  end if;
  return new;
end;
$$;

-- The set's copies come from the log's own copy of the routine.
create or replace function public.workout_set_snapshot()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_line  jsonb;
  v_count smallint;
begin
  if new.routine_exercise_id is not null then
    select x into v_line
    from public.workout_logs l, jsonb_array_elements(l.routine_copy) x
    where l.id = new.workout_log_id and l.user_id = new.user_id and (x ->> 'id')::bigint = new.routine_exercise_id;
    if not found then
      raise exception 'Routine line not found';
    end if;
    new.exercise_name := v_line ->> 'name';
    new.uses_dumbbell := (v_line ->> 'uses_dumbbell')::boolean;
    v_count           := (v_line ->> 'dumbbell_count')::smallint;
    new.unit          := v_line ->> 'unit';
    new.target_min    := (v_line ->> 'target_min')::smallint;
    new.target_max    := (v_line ->> 'target_max')::smallint;
    new.per_side      := v_line ->> 'per_side';
    -- the links stay empty when an admin deleted the exercise or the line during the workout
    new.exercise_id         := (select e.id from public.exercises e where e.id = (v_line ->> 'exercise_id')::bigint);
    new.routine_exercise_id := (select x.id from public.routine_exercises x where x.id = new.routine_exercise_id);
  else
    select e.name, e.uses_dumbbell, e.dumbbell_count into new.exercise_name, new.uses_dumbbell, v_count
    from public.exercises e where e.id = new.exercise_id;
    if not found then
      raise exception 'Exercise not found';
    end if;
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

-- Same as 20261219130000, but the lines come from the log's copy of the routine.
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
  v_line      jsonb;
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
    select x into v_line from jsonb_array_elements(v_log.routine_copy) x
    where (x ->> 'id')::bigint = (v_set ->> 'routine_exercise_id')::bigint;
    if not found then
      raise exception 'A set is not part of this routine' using errcode = 'check_violation';
    end if;
    if (v_set ->> 'set_number')::int > (v_line ->> 'sets')::int then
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

    if (v_line ->> 'uses_dumbbell')::boolean then
      if v_kind = 'adjustable' then
        if not public.plates_fit(v_plates, (v_line ->> 'dumbbell_count')::int, v_ends, v_kg) then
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
       (v_line ->> 'exercise_id')::bigint, (v_line ->> 'id')::bigint, v_value, v_kg, v_ends);
  end loop;

  return v_log;
end;
$$;

-- Everything the phone's Workout tab and the AI coach need about the caller's own program.
create function public.my_program()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  p     public.profiles;
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  perform public.program_settle(v_uid);
  select * into p from public.profiles pr where pr.id = v_uid;
  if not found then
    raise exception 'Profile not found' using errcode = 'P0002';
  end if;
  return jsonb_build_object(
    'onboarding_completed', p.onboarding_completed, 'fitness_level', p.fitness_level, 'equipment', p.equipment,
    'days_per_week', p.days_per_week, 'dumbbell_kind', p.dumbbell_kind, 'dumbbell_weights_kg', p.dumbbell_weights_kg,
    'dumbbell_plates', p.dumbbell_plates, 'program_day', p.program_day, 'program_day_from', p.program_day_from,
    'schedule', (select coalesce(jsonb_agg(jsonb_build_object('weekday', s.step, 'day_number', r.day_number) order by s.step), '[]')
                 from public.program_schedule(v_uid) s left join public.routines r on r.id = s.routine_id),
    'routines', (
      select coalesce(jsonb_agg(jsonb_build_object(
          'id', r.id, 'fitness_level', r.fitness_level, 'equipment', r.equipment, 'day_number', r.day_number,
          'title', r.title, 'rest_seconds', r.rest_seconds, 'lines', public.program_lines_json(v_uid, r.id),
          'left_out', (select coalesce(jsonb_agg(jsonb_build_object('name', l.name, 'pain_areas', to_jsonb(l.pain_areas))
                                                 order by l.line_position), '[]')
                       from public.program_lines(v_uid, r.id) l where l.what = 'removed')) order by r.day_number), '[]')
      from public.routines r
      where r.id in (select s.routine_id from public.program_schedule(v_uid) s)));
end;
$$;

revoke execute on function public.program_lines(uuid, bigint) from public, anon, authenticated;
revoke execute on function public.program_schedule(uuid) from public, anon, authenticated;
revoke execute on function public.program_next(uuid, smallint, date) from public, anon, authenticated;
revoke execute on function public.program_settle(uuid) from public, anon, authenticated;
revoke execute on function public.program_lines_json(uuid, bigint) from public, anon, authenticated;
revoke execute on function public.workout_check(uuid, bigint, date) from public, anon, authenticated;
revoke execute on function public.start_workout(bigint) from public, anon;
revoke execute on function public.my_program() from public, anon;
grant execute on function public.start_workout(bigint) to authenticated;
grant execute on function public.my_program() to authenticated;

-- ---------------------------------------------------------------
-- 6) The page: exercises
-- ---------------------------------------------------------------
create function public.admin_list_exercises(
  p_search    text default null,
  p_equipment text default null,   -- 'bodyweight', '1' or '2' (dumbbells)
  p_muscle    text default null,   -- a muscle group it has in a routine
  p_used      boolean default null,
  p_safety    boolean default null, -- has at least one safety rule
  p_id        bigint default null,
  p_limit     int default 10,
  p_offset    int default 0
)
returns table (
  id bigint, name text, dumbbell_count smallint, muscle_groups text[], routine_count bigint, rule_count bigint,
  added_by_name text, updated_at timestamptz, total bigint
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  q text := lower(regexp_replace(trim(coalesce(p_search, '')), '\s+', ' ', 'g'));
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  return query
  with rows as (
    select e.*, lower(e.name) as n,
           coalesce((select array_agg(distinct x.muscle_group order by x.muscle_group)
                     from public.routine_exercises x where x.exercise_id = e.id), '{}') as groups,
           (select count(*) from public.routine_exercises x where x.exercise_id = e.id) as routines,
           (select count(*) from public.pain_rules k where k.exercise_id = e.id) as rules
    from public.exercises e
  )
  select h.id, h.name, h.dumbbell_count, h.groups, h.routines, h.rules,
         case when h.starting_one then 'admin'
              when p.id is not null then coalesce(nullif(concat_ws(' ', p.first_name, p.last_name), ''), 'admin') end,
         h.updated_at, count(*) over ()
  from rows h
  left join public.profiles p on p.id = h.added_by
  where (p_id is null or h.id = p_id)
    and (p_equipment is null or p_equipment = coalesce(h.dumbbell_count::text, 'bodyweight'))
    and (p_muscle is null or p_muscle = any (h.groups))
    and (p_used is null or p_used = (h.routines > 0))
    and (p_safety is null or p_safety = (h.rules > 0))
    and not exists (select 1 from regexp_split_to_table(q, ' ') w where w <> '' and strpos(h.n, w) = 0)
  order by case when q = '' or h.n = q then 0 when starts_with(h.n, q) then 1 else 2 end, h.n, h.id
  limit least(greatest(p_limit, 1), 100) offset greatest(p_offset, 0);
end;
$$;

-- Where an exercise is used, and its safety filter.
create function public.admin_exercise_details(p_id bigint)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  return jsonb_build_object(
    'routines', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'fitness_level', r.fitness_level,
                   'equipment', r.equipment, 'day_number', r.day_number, 'title', r.title)
                   order by array_position(array['beginner', 'intermediate', 'advanced'], r.fitness_level), r.equipment, r.day_number), '[]')
                 from public.routine_exercises x join public.routines r on r.id = x.routine_id where x.exercise_id = p_id),
    'replacement_for', (select coalesce(jsonb_agg(distinct e.name), '[]')
                 from public.pain_rules k join public.exercises e on e.id = k.exercise_id where k.replacement_exercise_id = p_id),
    'rules', (select coalesce(jsonb_agg(jsonb_build_object('pain_area', k.pain_area, 'action', k.action,
                   'replacement_exercise_id', k.replacement_exercise_id, 'replacement_name', e.name,
                   'replacement_dumbbell', e.uses_dumbbell,
                   'target_min', k.target_min, 'target_max', k.target_max, 'unit', k.unit, 'per_side', k.per_side)), '[]')
                 from public.pain_rules k left join public.exercises e on e.id = k.replacement_exercise_id
                 where k.exercise_id = p_id));
end;
$$;

-- Saves an exercise and its safety filter together. p_dumbbells empty = bodyweight. Pictures and how-to text are
-- not touched. p_updated_at = the exercise as the admin opened it.
create function public.admin_save_exercise(
  p_id         bigint,
  p_updated_at timestamptz,
  p_name       text,
  p_dumbbells  smallint,
  p_rules      jsonb
)
returns bigint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  now_at timestamptz;
  v_id   bigint := p_id;
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  if p_id is null then
    insert into public.exercises (name, uses_dumbbell, dumbbell_count)
    values (trim(p_name), p_dumbbells is not null, p_dumbbells) returning id into v_id;
  else
    select e.updated_at into now_at from public.exercises e where e.id = p_id for update;
    if not found then
      raise exception 'This exercise no longer exists' using errcode = 'P0002', hint = 'gone';
    end if;
    if p_updated_at is distinct from now_at then
      raise exception 'Someone else changed this exercise' using errcode = 'P0001', hint = 'changed';
    end if;
    delete from public.pain_rules k where k.exercise_id = p_id;
    update public.exercises e set name = trim(p_name), uses_dumbbell = p_dumbbells is not null, dumbbell_count = p_dumbbells
    where e.id = p_id;
  end if;
  if exists (select 1 from jsonb_array_elements(coalesce(p_rules, '[]')) x
             where x ->> 'replacement_exercise_id' is not null
               and not exists (select 1 from public.exercises e where e.id = (x ->> 'replacement_exercise_id')::bigint)) then
    raise exception 'A replacement no longer exists' using errcode = 'P0002', hint = 'replacement_gone';
  end if;
  insert into public.pain_rules (exercise_id, pain_area, action, replacement_exercise_id, target_min, target_max, unit, per_side)
  select v_id, r.pain_area, r.action, r.replacement_exercise_id, r.target_min, r.target_max, r.unit, r.per_side
  from jsonb_populate_recordset(null::public.pain_rules, coalesce(p_rules, '[]')) r;
  set constraints public.exercises_check_equipment immediate;   -- say it now, not at the very end
  return v_id;
end;
$$;

create function public.admin_delete_exercise(p_id bigint)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  if exists (select 1 from public.routine_exercises x where x.exercise_id = p_id)
     or exists (select 1 from public.pain_rules k where k.replacement_exercise_id = p_id) then
    raise exception 'A routine or a safety filter uses this exercise' using errcode = 'P0001', hint = 'in_use';
  end if;
  delete from public.exercises e where e.id = p_id;   -- its own safety rules go with it
  if not found then
    raise exception 'This exercise no longer exists' using errcode = 'P0002', hint = 'gone';
  end if;
end;
$$;

-- ---------------------------------------------------------------
-- 6) The page: routines
-- ---------------------------------------------------------------
create function public.admin_list_routines(
  p_search    text default null,    -- the name or an exercise in it
  p_level     text default null,
  p_equipment text default null,
  p_shown     boolean default null, -- has days = users get it
  p_id        bigint default null,
  p_limit     int default 10,
  p_offset    int default 0
)
returns table (
  id bigint, title text, day_number smallint, fitness_level text, equipment text, rest_seconds smallint,
  exercise_count bigint, set_count bigint, shown boolean, added_by_name text, updated_at timestamptz, total bigint
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  q text := lower(regexp_replace(trim(coalesce(p_search, '')), '\s+', ' ', 'g'));
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  return query
  with rows as (
    select r.*, c.lines, c.sets, c.names, exists (select 1 from public.workout_schedule s where s.routine_id = r.id) as has_days
    from public.routines r
    cross join lateral (
      select count(*) as lines, coalesce(sum(x.sets), 0) as sets, string_agg(e.name, ' ') as names
      from public.routine_exercises x join public.exercises e on e.id = x.exercise_id where x.routine_id = r.id) c
  )
  select h.id, h.title, h.day_number, h.fitness_level, h.equipment, h.rest_seconds, h.lines, h.sets, h.has_days,
         case when h.starting_one then 'admin'
              when p.id is not null then coalesce(nullif(concat_ws(' ', p.first_name, p.last_name), ''), 'admin') end,
         h.updated_at, count(*) over ()
  from rows h
  left join public.profiles p on p.id = h.added_by
  where (p_id is null or h.id = p_id)
    and (p_level is null or h.fitness_level = p_level)
    and (p_equipment is null or h.equipment = p_equipment)
    and (p_shown is null or h.has_days = p_shown)
    and not exists (select 1 from regexp_split_to_table(q, ' ') w
                    where w <> '' and strpos(lower(concat_ws(' ', h.title, 'routine ' || h.day_number, h.names)), w) = 0)
  order by array_position(array['beginner', 'intermediate', 'advanced'], h.fitness_level), h.equipment, h.day_number
  limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0);
end;
$$;

-- Saves a routine: its lines and its days together. p_id empty = a new one. p_lines in order:
--   [{"exercise_id": 5, "muscle_group": "Legs", "sets": 3, "target_min": 8, "target_max": 10, "unit": "reps", "per_side": null}]
-- p_days: [{"days_per_week": 3, "day": 1, "was": 12}]; "was" = the routine the admin saw on that day (empty = rest day).
-- A line keeps its id as long as its exercise stays in the routine.
create function public.admin_save_routine(
  p_id           bigint,
  p_updated_at   timestamptz,
  p_title        text,
  p_level        text,
  p_equipment    text,
  p_rest_seconds smallint,
  p_lines        jsonb,
  p_days         jsonb
)
returns bigint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_title text := nullif(trim(coalesce(p_title, '')), '');
  old     public.routines;
  v_id    bigint := p_id;
  n       int;
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  perform pg_advisory_xact_lock(350035);   -- one routine at a time: the days belong to several routines
  if coalesce(jsonb_array_length(p_lines), 0) not between 1 and 30 then
    raise exception 'A routine needs 1 to 30 exercises' using errcode = 'P0001', hint = 'lines';
  end if;
  if (select count(distinct x ->> 'exercise_id') from jsonb_array_elements(p_lines) x) <> jsonb_array_length(p_lines) then
    raise exception 'An exercise can be in a routine only once' using errcode = 'P0001', hint = 'twice';
  end if;
  if exists (select 1 from jsonb_array_elements(p_lines) x
             where not exists (select 1 from public.exercises e where e.id = (x ->> 'exercise_id')::bigint)) then
    raise exception 'An exercise in this routine no longer exists' using errcode = 'P0002', hint = 'exercise_gone';
  end if;

  if p_id is null then
    if v_title is null then
      raise exception 'A routine needs a name' using errcode = 'P0001', hint = 'name';
    end if;
    insert into public.routines (fitness_level, equipment, day_number, title, rest_seconds)
    values (p_level, p_equipment,
            (select coalesce(max(r.day_number), 0) + 1 from public.routines r
             where r.fitness_level = p_level and r.equipment = p_equipment), v_title, p_rest_seconds)
    returning id into v_id;
  else
    select * into old from public.routines r where r.id = p_id for update;
    if not found then
      raise exception 'This routine no longer exists' using errcode = 'P0002', hint = 'gone';
    end if;
    if p_updated_at is distinct from old.updated_at then
      raise exception 'Someone else changed this routine' using errcode = 'P0001', hint = 'changed';
    end if;
    if v_title is null and old.title is not null then   -- the two Beginner routines never had a name
      raise exception 'A routine needs a name' using errcode = 'P0001', hint = 'name';
    end if;
    if (p_level, p_equipment) is distinct from (old.fitness_level, old.equipment) then
      if exists (select 1 from public.workout_schedule s where s.routine_id = p_id) then
        raise exception 'Users have this routine' using errcode = 'P0001', hint = 'has_days';
      end if;
      update public.routines r set fitness_level = p_level, equipment = p_equipment,
        day_number = (select coalesce(max(o.day_number), 0) + 1 from public.routines o
                      where o.fitness_level = p_level and o.equipment = p_equipment)
      where r.id = p_id;
    end if;
    -- always written, so updated_at also moves when only the lines or days changed
    update public.routines r set title = v_title, rest_seconds = p_rest_seconds where r.id = p_id;
    delete from public.routine_exercises x where x.routine_id = p_id
      and x.exercise_id not in (select (l ->> 'exercise_id')::bigint from jsonb_array_elements(p_lines) l);
    update public.routine_exercises x set position = x.position + 1000 where x.routine_id = p_id;
  end if;

  insert into public.routine_exercises as x
    (routine_id, position, exercise_id, muscle_group, sets, target_min, target_max, unit, per_side)
  select v_id, l.n, r.exercise_id, r.muscle_group, r.sets, r.target_min, r.target_max, r.unit, r.per_side
  from jsonb_array_elements(p_lines) with ordinality l(line, n)
  cross join lateral jsonb_populate_record(null::public.routine_exercises, l.line) r
  order by l.n
  on conflict (routine_id, exercise_id) do update set
    position = excluded.position, muscle_group = excluded.muscle_group, sets = excluded.sets,
    target_min = excluded.target_min, target_max = excluded.target_max, unit = excluded.unit, per_side = excluded.per_side;
  set constraints public.routines_check_equipment immediate;

  -- the days
  select count(*) into n
  from jsonb_to_recordset(coalesce(p_days, '[]')) d(days_per_week int, day int, was bigint)
  join public.workout_schedule s on s.fitness_level = p_level and s.equipment = p_equipment
    and s.days_per_week = d.days_per_week and s.weekday = d.day
  where s.routine_id is not distinct from d.was or s.routine_id = v_id;
  if n <> jsonb_array_length(coalesce(p_days, '[]')) then
    raise exception 'Someone else changed the days' using errcode = 'P0001', hint = 'days_changed';
  end if;
  -- the routines that lose a day also count as changed, for an admin who has them open
  update public.routines r set title = r.title
  where r.id <> v_id and r.id in (
    select s.routine_id
    from jsonb_to_recordset(coalesce(p_days, '[]')) d(days_per_week int, day int, was bigint)
    join public.workout_schedule s on s.fitness_level = p_level and s.equipment = p_equipment
      and s.days_per_week = d.days_per_week and s.weekday = d.day);
  update public.workout_schedule s
  set routine_id = case when d.picked then v_id end
  from (select w.days_per_week, w.weekday, exists (
          select 1 from jsonb_to_recordset(coalesce(p_days, '[]')) k(days_per_week int, day int)
          where k.days_per_week = w.days_per_week and k.day = w.weekday) as picked
        from public.workout_schedule w where w.fitness_level = p_level and w.equipment = p_equipment) d
  where s.fitness_level = p_level and s.equipment = p_equipment
    and s.days_per_week = d.days_per_week and s.weekday = d.weekday
    and ((d.picked and s.routine_id is distinct from v_id) or (not d.picked and s.routine_id = v_id));
  return v_id;
end;
$$;

create function public.admin_delete_routine(p_id bigint)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  perform pg_advisory_xact_lock(350035);
  if exists (select 1 from public.workout_schedule s where s.routine_id = p_id) then
    raise exception 'Users have this routine' using errcode = 'P0001', hint = 'has_days';
  end if;
  delete from public.routines r where r.id = p_id;   -- its lines go with it; old workouts keep their copy
  if not found then
    raise exception 'This routine no longer exists' using errcode = 'P0002', hint = 'gone';
  end if;
end;
$$;

revoke execute on function public.admin_list_exercises(text, text, text, boolean, boolean, bigint, int, int) from public, anon;
revoke execute on function public.admin_exercise_details(bigint) from public, anon;
revoke execute on function public.admin_save_exercise(bigint, timestamptz, text, smallint, jsonb) from public, anon;
revoke execute on function public.admin_delete_exercise(bigint) from public, anon;
revoke execute on function public.admin_list_routines(text, text, text, boolean, bigint, int, int) from public, anon;
revoke execute on function public.admin_save_routine(bigint, timestamptz, text, text, text, smallint, jsonb, jsonb) from public, anon;
revoke execute on function public.admin_delete_routine(bigint) from public, anon;
grant execute on function public.admin_list_exercises(text, text, text, boolean, boolean, bigint, int, int) to authenticated;
grant execute on function public.admin_exercise_details(bigint) to authenticated;
grant execute on function public.admin_save_exercise(bigint, timestamptz, text, smallint, jsonb) to authenticated;
grant execute on function public.admin_delete_exercise(bigint) to authenticated;
grant execute on function public.admin_list_routines(text, text, text, boolean, bigint, int, int) to authenticated;
grant execute on function public.admin_save_routine(bigint, timestamptz, text, text, text, smallint, jsonb, jsonb) to authenticated;
grant execute on function public.admin_delete_routine(bigint) to authenticated;
