-- Tweak 1: the exercise dataset (1,324 exercises, English only) in the exercises table (Allen, 2026-12-22).
-- 1) exercises: equipment, body part, muscles, how-to steps, picture and GIF.
-- 2) A private storage folder for the pictures and GIFs: signed-in users read, nobody writes from the app.
-- 3) The Web Admin's exercise functions, with the new details.
-- The exercises are loaded after this with supabase/seed/exercises.sql. Routines, days, logs and program_lines()
-- are not touched.

-- ---------------------------------------------------------------
-- 1) Exercises
-- ---------------------------------------------------------------
alter table public.exercises
  add column dataset_id        text unique check (dataset_id ~ '^[0-9]{4}$'),
  add column equipment         text,
  add column body_part         text check (body_part in ('back', 'cardio', 'chest', 'lower arms', 'lower legs', 'neck',
    'shoulders', 'upper arms', 'upper legs', 'waist')),
  add column target_muscle     text check (target_muscle in ('abductors', 'abs', 'adductors', 'biceps', 'calves',
    'cardiovascular system', 'delts', 'forearms', 'glutes', 'hamstrings', 'lats', 'levator scapulae', 'pectorals',
    'quads', 'serratus anterior', 'spine', 'traps', 'triceps', 'upper back')),
  add column secondary_muscles text[] not null default '{}' check (cardinality(secondary_muscles) <= 10),
  add column instruction_steps text[] not null default '{}' check (cardinality(instruction_steps) <= 30),
  add column gif_path          text;

update public.exercises set equipment = case when uses_dumbbell then 'dumbbell' else 'bodyweight' end;
alter table public.exercises
  alter column equipment set not null,
  add constraint exercises_equipment_known check (equipment in ('assisted', 'band', 'barbell', 'bodyweight', 'bosu ball',
    'cable', 'dumbbell', 'elliptical machine', 'ez barbell', 'hammer', 'kettlebell', 'leverage machine', 'medicine ball',
    'olympic barbell', 'resistance band', 'roller', 'rope', 'skierg machine', 'sled machine', 'smith machine',
    'stability ball', 'stationary bike', 'stepmill machine', 'tire', 'trap bar', 'upper body ergometer', 'weighted',
    'wheel roller')),
  add constraint exercises_equipment_matches check (uses_dumbbell = (equipment = 'dumbbell'));

comment on column public.exercises.dataset_id is 'Number in the exercise dataset; empty = not from it';
comment on column public.exercises.equipment is 'What it needs; dumbbell exactly when uses_dumbbell';
comment on column public.exercises.instruction_steps is 'How to do it, one step per item; empty = no how-to yet';
comment on column public.exercises.instructions is 'The steps as one text; written by the database';
comment on column public.exercises.image_path is 'Picture in storage folder exercise-media (© Gym visual, https://gymvisual.com/)';
comment on column public.exercises.gif_path is 'GIF in storage folder exercise-media (© Gym visual, https://gymvisual.com/)';

-- The full text always equals the steps. A new exercise saved without its equipment gets the plain one.
create function public.exercise_fill_in()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.instructions := nullif(array_to_string(new.instruction_steps, ' '), '');
  if new.equipment is null then
    new.equipment := case when new.uses_dumbbell then 'dumbbell' else 'bodyweight' end;
  end if;
  return new;
end;
$$;
revoke execute on function public.exercise_fill_in() from public, anon, authenticated;
create trigger exercises_fill_in before insert or update on public.exercises
  for each row execute function public.exercise_fill_in();

-- ---------------------------------------------------------------
-- 2) Storage: exercise-media (private). Only a read policy: files are put there with the Supabase tool.
-- ---------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('exercise-media', 'exercise-media', false, 2097152, array['image/jpeg', 'image/gif'])
on conflict (id) do nothing;

create policy "exercise-media: signed-in users read"
  on storage.objects for select to authenticated
  using (bucket_id = 'exercise-media');

-- ---------------------------------------------------------------
-- 3) The Web Admin's functions (from 20261223090000_admin_workouts.sql)
-- ---------------------------------------------------------------
drop function public.admin_list_exercises(text, text, text, boolean, boolean, bigint, int, int);
drop function public.admin_save_exercise(bigint, timestamptz, text, smallint, jsonb);

create function public.admin_list_exercises(
  p_search    text default null,
  p_equipment text default null,   -- its equipment, '1' or '2' (dumbbells), 'no_dumbbell'
  p_muscle    text default null,   -- a muscle group it has in a routine
  p_used      boolean default null,
  p_safety    boolean default null, -- has at least one safety rule
  p_id        bigint default null,
  p_limit     int default 10,
  p_offset    int default 0,
  p_body_part text default null
)
returns table (
  id bigint, name text, equipment text, body_part text, target_muscle text, dumbbell_count smallint,
  muscle_groups text[], routine_count bigint, rule_count bigint,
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
  select h.id, h.name, h.equipment, h.body_part, h.target_muscle, h.dumbbell_count, h.groups, h.routines, h.rules,
         case when h.starting_one then 'admin'
              when p.id is not null then coalesce(nullif(concat_ws(' ', p.first_name, p.last_name), ''), 'admin') end,
         h.updated_at, count(*) over ()
  from rows h
  left join public.profiles p on p.id = h.added_by
  where (p_id is null or h.id = p_id)
    and (p_equipment is null or p_equipment in (h.equipment, h.dumbbell_count::text)
         or (p_equipment = 'no_dumbbell' and not h.uses_dumbbell))
    and (p_body_part is null or p_body_part = h.body_part)
    and (p_muscle is null or p_muscle = any (h.groups))
    and (p_used is null or p_used = (h.routines > 0))
    and (p_safety is null or p_safety = (h.rules > 0))
    and not exists (select 1 from regexp_split_to_table(q, ' ') w where w <> '' and strpos(h.n, w) = 0)
  order by case when q = '' or h.n = q then 0 when starts_with(h.n, q) then 1 else 2 end, h.n, h.id
  limit least(greatest(p_limit, 1), 100) offset greatest(p_offset, 0);
end;
$$;

-- Where an exercise is used, its safety filter, and its how-to, other muscles and pictures.
create or replace function public.admin_exercise_details(p_id bigint)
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
                 where k.exercise_id = p_id))
    || (select jsonb_build_object('secondary_muscles', e.secondary_muscles, 'steps', e.instruction_steps,
                   'image_path', e.image_path, 'gif_path', e.gif_path) from public.exercises e where e.id = p_id);
end;
$$;

-- Saves an exercise and its safety filter together. p_dumbbells = 1 or 2 for a dumbbell exercise, otherwise empty.
-- p_details: equipment, body_part, target_muscle, secondary_muscles, steps; empty = these stay as they are.
-- The pictures are not touched. p_updated_at = the exercise as the admin opened it.
create function public.admin_save_exercise(
  p_id         bigint,
  p_updated_at timestamptz,
  p_name       text,
  p_dumbbells  smallint,
  p_rules      jsonb,
  p_details    jsonb default null
)
returns bigint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  now_at timestamptz;
  v_id   bigint := p_id;
  v_equipment text := coalesce(p_details ->> 'equipment', case when p_dumbbells is not null then 'dumbbell' end);
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  if p_id is null then
    insert into public.exercises (name, equipment, uses_dumbbell, dumbbell_count)
    values (trim(p_name), v_equipment, p_dumbbells is not null, p_dumbbells) returning id into v_id;
  else
    select e.updated_at into now_at from public.exercises e where e.id = p_id for update;
    if not found then
      raise exception 'This exercise no longer exists' using errcode = 'P0002', hint = 'gone';
    end if;
    if p_updated_at is distinct from now_at then
      raise exception 'Someone else changed this exercise' using errcode = 'P0001', hint = 'changed';
    end if;
    delete from public.pain_rules k where k.exercise_id = p_id;
    update public.exercises e set name = trim(p_name), uses_dumbbell = p_dumbbells is not null, dumbbell_count = p_dumbbells,
      equipment = coalesce(v_equipment, nullif(e.equipment, 'dumbbell'), 'bodyweight')
    where e.id = p_id;
  end if;
  if p_details is not null then
    update public.exercises e set
      body_part = nullif(p_details ->> 'body_part', ''),
      target_muscle = nullif(p_details ->> 'target_muscle', ''),
      secondary_muscles = array(select trim(m) from jsonb_array_elements_text(coalesce(p_details -> 'secondary_muscles', '[]'))
                                with ordinality x(m, n) where trim(m) <> '' order by n),
      instruction_steps = array(select trim(s) from jsonb_array_elements_text(coalesce(p_details -> 'steps', '[]'))
                                with ordinality x(s, n) where trim(s) <> '' order by n)
    where e.id = v_id;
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

revoke execute on function public.admin_list_exercises(text, text, text, boolean, boolean, bigint, int, int, text) from public, anon;
revoke execute on function public.admin_save_exercise(bigint, timestamptz, text, smallint, jsonb, jsonb) from public, anon;
grant execute on function public.admin_list_exercises(text, text, text, boolean, boolean, bigint, int, int, text) to authenticated;
grant execute on function public.admin_save_exercise(bigint, timestamptz, text, smallint, jsonb, jsonb) to authenticated;
