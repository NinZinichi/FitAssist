-- Step 2.5: Profile & Settings.
-- 1) save_conditions(): replaces the user's pain areas, allergies and foods to avoid in one go
--    (all or nothing), for the "Physical Conditions & Allergies" edit screen.
--    save_onboarding() now uses it too, so both follow the same rules.
-- 2) Profile photo path: must point into the user's own folder in the avatars bucket.

-- ---------------------------------------------------------------
-- 1) Pain areas + allergies + foods to avoid
-- Runs with the caller's own rights (security invoker): users can only change their own rows.
-- p_other_allergies: [{"name": "Sesame", "food_ids": [12, 34]}, ...]
-- An empty pain list = "None"; an empty allergy list (and no others) = "None".
-- ---------------------------------------------------------------
create or replace function public.save_conditions(
  p_pain_areas      text[],
  p_allergens       text[],
  p_other_allergies jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid   uuid := (select auth.uid());
  v_other jsonb;
  v_id    bigint;
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;

  delete from public.user_pain_areas where user_id = v_uid;
  insert into public.user_pain_areas (user_id, pain_area)
  select distinct v_uid, a from unnest(coalesce(p_pain_areas, '{}')) a;

  -- Removing an allergy also removes its foods to avoid.
  delete from public.user_allergies where user_id = v_uid;
  insert into public.user_allergies (user_id, allergen)
  select distinct v_uid, a from unnest(coalesce(p_allergens, '{}')) a;

  for v_other in select * from jsonb_array_elements(coalesce(p_other_allergies, '[]'))
  loop
    insert into public.user_allergies (user_id, other_name)
    values (v_uid, trim(v_other ->> 'name'))
    returning id into v_id;

    insert into public.user_avoided_foods (user_allergy_id, user_id, food_id)
    select distinct v_id, v_uid, f::bigint
    from jsonb_array_elements_text(coalesce(v_other -> 'food_ids', '[]')) f;
  end loop;
end;
$$;

revoke execute on function public.save_conditions(text[], text[], jsonb) from public, anon;
grant execute on function public.save_conditions(text[], text[], jsonb) to authenticated;

-- Same as in 2.4, but the pain areas and allergies part now calls save_conditions().
create or replace function public.save_onboarding(
  p_sex                 text,
  p_birthdate           date,
  p_height_cm           numeric,
  p_weight_kg           numeric,
  p_activity_factor     numeric,
  p_fitness_level       text,
  p_equipment           text,
  p_dumbbell_weights_kg numeric[],
  p_days_per_week       int,
  p_goal                text,
  p_pain_areas          text[],
  p_allergens           text[],
  p_other_allergies     jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  if p_sex is null or p_birthdate is null or p_height_cm is null or p_weight_kg is null
     or p_activity_factor is null or p_fitness_level is null or p_equipment is null
     or p_days_per_week is null or p_goal is null then
    raise exception 'Every onboarding answer is needed' using errcode = 'check_violation';
  end if;

  update public.profiles set
    sex                  = p_sex,
    birthdate            = p_birthdate,
    height_cm            = p_height_cm,
    activity_factor      = p_activity_factor,
    fitness_level        = p_fitness_level,
    equipment            = p_equipment,
    dumbbell_weights_kg  = case when p_equipment = 'dumbbells'
                                then coalesce(p_dumbbell_weights_kg, '{}') else '{}' end,
    days_per_week        = p_days_per_week,
    goal                 = p_goal,
    onboarding_completed = true
  where id = v_uid;
  if not found then
    raise exception 'Profile not found';
  end if;

  -- Today's weight (Philippine date); a second save today replaces it.
  insert into public.body_weights (user_id, weight_kg)
  values (v_uid, p_weight_kg)
  on conflict (user_id, recorded_on) do update set weight_kg = excluded.weight_kg;

  perform public.save_conditions(p_pain_areas, p_allergens, p_other_allergies);
end;
$$;

-- ---------------------------------------------------------------
-- 2) Profile photo: only a file inside the user's own folder, e.g.
--    "<user id>/photo-1734500000000.jpg". No "..", no other folders.
-- ---------------------------------------------------------------
alter table public.profiles add constraint profiles_photo_path_check check (
  photo_path is null
  or (photo_path ~ ('^' || id::text || '/[A-Za-z0-9_-]{1,60}\.(jpg|jpeg|png|webp)$'))
);
