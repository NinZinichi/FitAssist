-- Tweak 2: admins can give an exercise their own picture or GIF (Allen, 2026-12-22).
-- 1) exercises: the own picture, who made it, and "no picture". image_path and gif_path (the dataset's, © Gym visual)
--    are never changed, so "Use Original Picture" can always bring them back.
--    What to show: own_picture_path, else nothing when picture_hidden, else gif_path.
-- 2) Storage: admins may add and delete files in exercise-media/own/ only. Now up to 5 MB, also PNG and WebP.
-- 3) admin_exercise_details and admin_save_exercise know the own picture.

alter table public.exercises
  add column own_picture_path text unique check (own_picture_path ~ '^own/[0-9a-z-]+\.(jpg|png|webp|gif)$'),
  add column picture_credit   text check (picture_credit = trim(picture_credit) and length(picture_credit) between 1 and 80),
  add column picture_hidden   boolean not null default false,
  add constraint exercises_credit_needs_picture check (picture_credit is null or own_picture_path is not null),
  add constraint exercises_hidden_without_own check (not (picture_hidden and own_picture_path is not null));
comment on column public.exercises.own_picture_path is 'Picture or GIF added by an admin, in storage folder exercise-media/own; shown instead of gif_path';
comment on column public.exercises.picture_credit is 'Who made the own picture; empty = not filled in. Never for the dataset''s pictures (© Gym visual)';
comment on column public.exercises.picture_hidden is 'An admin removed the picture: show none';

update storage.buckets set file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/gif']
where id = 'exercise-media';

create policy "exercise-media: admins add own pictures"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'exercise-media' and (storage.foldername(name))[1] = 'own' and (select public.is_admin()));
create policy "exercise-media: admins delete own pictures"
  on storage.objects for delete to authenticated
  using (bucket_id = 'exercise-media' and (storage.foldername(name))[1] = 'own' and (select public.is_admin()));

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
                   'image_path', e.image_path, 'gif_path', e.gif_path,
                   'own_picture_path', e.own_picture_path, 'picture_credit', e.picture_credit, 'picture_hidden', e.picture_hidden) from public.exercises e where e.id = p_id);
end;
$$;

-- p_details also takes picture: {own, credit, hidden}; without it the picture stays as it is.
create or replace function public.admin_save_exercise(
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
    if p_details ? 'picture' then
      update public.exercises e set
        own_picture_path = p_details -> 'picture' ->> 'own',
        picture_credit = nullif(trim(p_details -> 'picture' ->> 'credit'), ''),
        picture_hidden = coalesce((p_details -> 'picture' ->> 'hidden')::boolean, false)
      where e.id = v_id;
    end if;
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
