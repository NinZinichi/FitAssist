-- Step 2.4: onboarding.
-- 1) Goals: only General Fitness, Muscle Gain, Fat Loss (Endurance removed, Allen 2026-12-18).
-- 2) Dumbbell weights: 0.5-100 kg each, no repeats, at most 20; at least 1 when "dumbbells".
-- 3) save_onboarding(): saves every onboarding answer in one go (all or nothing).
-- 4) email_is_taken(): yes/no "does this email already have an account?" for the
--    Create Account screen, before signing in (Allen's decision 2026-12-18).
-- 5) search_foods_public(): food name search before signing in, for "foods to avoid"
--    on Step 5 (Allen's decision 2026-12-18). Public FNRI data only: id and names.

-- ---------------------------------------------------------------
-- 1) Goals
-- ---------------------------------------------------------------
alter table public.profiles drop constraint profiles_goal_check;
alter table public.profiles add constraint profiles_goal_check
  check (goal in ('general_fitness', 'muscle_gain', 'fat_loss'));

-- Same math as before (SPEC 6b formulas 1-5), without Endurance.
create or replace function public.compute_daily_target(p_user uuid, p_date date, p_create boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  p       record;
  v_w     numeric;
  v_age   int;
  v_bmi   numeric;
  v_bmr   numeric;
  v_tdee  numeric;
  v_adj   numeric;
  v_kcal  numeric;
  v_gkg   numeric;
  v_prot  numeric;
  v_fat   numeric;
  v_carbs numeric;
begin
  if not p_create and not exists (
    select 1 from public.daily_targets where user_id = p_user and target_date = p_date
  ) then
    return;
  end if;

  select * into p from public.profiles where id = p_user;
  if not found or p.sex is null or p.birthdate is null or p.height_cm is null
     or p.activity_factor is null or p.goal is null then
    return;
  end if;

  select bw.weight_kg into v_w from public.body_weights bw
  where bw.user_id = p_user and bw.recorded_on <= p_date
  order by bw.recorded_on desc limit 1;
  if v_w is null then
    return;
  end if;

  v_age  := extract(year from age(p_date, p.birthdate));                        -- full years
  v_bmi  := round(v_w / ((p.height_cm / 100.0) ^ 2), 1);                         -- formula 1
  v_bmr  := 10 * v_w + 6.25 * p.height_cm - 5 * v_age
            + case p.sex when 'male' then 5 else -161 end;                       -- formula 2
  v_tdee := v_bmr * p.activity_factor;                                           -- formula 3
  v_adj  := case p.goal
              when 'fat_loss'    then case when v_bmi < 18.5 then 0 else -500 end
              when 'muscle_gain' then 250
              else 0                                                             -- general fitness
            end;
  v_kcal := greatest(v_tdee + v_adj, v_bmr);                                     -- formula 4, never below BMR
  v_gkg  := case p.goal
              when 'fat_loss'    then 1.6
              when 'muscle_gain' then 1.6
              else 1.2                                                           -- general fitness
            end;
  v_prot  := v_gkg * v_w;                                                        -- formula 5
  v_fat   := v_kcal * 0.25 / 9;
  v_carbs := (v_kcal - v_prot * 4 - v_fat * 9) / 4;

  insert into public.daily_targets as t (
    user_id, target_date, weight_kg, height_cm, age, sex, activity_factor, goal, bmi,
    bmr, tdee, goal_adjustment, calories, protein_per_kg, protein_g, fat_g, carbs_g)
  values (
    p_user, p_date, v_w, p.height_cm, v_age, p.sex, p.activity_factor, p.goal, v_bmi,
    v_bmr, v_tdee, v_adj, v_kcal, v_gkg, v_prot, v_fat, v_carbs)
  on conflict (user_id, target_date) do update set
    weight_kg = excluded.weight_kg, height_cm = excluded.height_cm, age = excluded.age,
    sex = excluded.sex, activity_factor = excluded.activity_factor, goal = excluded.goal,
    bmi = excluded.bmi, bmr = excluded.bmr, tdee = excluded.tdee,
    goal_adjustment = excluded.goal_adjustment, calories = excluded.calories,
    protein_per_kg = excluded.protein_per_kg, protein_g = excluded.protein_g,
    fat_g = excluded.fat_g, carbs_g = excluded.carbs_g;
end;
$$;

revoke execute on function public.compute_daily_target(uuid, date, boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------
-- 2) Dumbbell weights
-- ---------------------------------------------------------------
create or replace function public.dumbbell_weights_ok(p_weights numeric[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(cardinality(p_weights), 0) <= 20
     and not exists (select 1 from unnest(p_weights) x where x is null or x < 0.5 or x > 100)
     and (select count(distinct x) from unnest(p_weights) x) = coalesce(cardinality(p_weights), 0);
$$;

revoke execute on function public.dumbbell_weights_ok(numeric[]) from public, anon, authenticated;

alter table public.profiles
  add constraint profiles_dumbbell_weights_check check (public.dumbbell_weights_ok(dumbbell_weights_kg)),
  add constraint profiles_dumbbells_need_weights_check
    check (equipment is distinct from 'dumbbells' or cardinality(dumbbell_weights_kg) >= 1);

-- ---------------------------------------------------------------
-- 3) Save every onboarding answer at once
-- Runs with the caller's own rights (security invoker), so all the usual rules apply:
-- users can only save into their own account.
-- p_other_allergies: [{"name": "Sesame", "food_ids": [12, 34]}, ...]
-- Saving again replaces the earlier pain areas, allergies and foods to avoid.
-- ---------------------------------------------------------------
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
  v_uid   uuid := (select auth.uid());
  v_other jsonb;
  v_id    bigint;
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

  -- Pain areas ("None" = an empty list).
  delete from public.user_pain_areas where user_id = v_uid;
  insert into public.user_pain_areas (user_id, pain_area)
  select distinct v_uid, a from unnest(coalesce(p_pain_areas, '{}')) a;

  -- Allergies (removing them also removes their foods to avoid).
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

revoke execute on function public.save_onboarding(text, date, numeric, numeric, numeric, text, text, numeric[], int, text, text[], text[], jsonb) from public, anon;
grant execute on function public.save_onboarding(text, date, numeric, numeric, numeric, text, text, numeric[], int, text, text[], text[], jsonb) to authenticated;

-- ---------------------------------------------------------------
-- 4) "Does this email already have an account?" (yes/no only)
-- Only confirmed accounts count: an email whose code was never entered can sign up again.
-- Gives nothing else about the account.
-- ---------------------------------------------------------------
create or replace function public.email_is_taken(p_email text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(char_length(p_email) <= 320, false) and exists (
    select 1 from auth.users u
    where lower(u.email) = lower(trim(p_email))
      and u.email_confirmed_at is not null
  );
$$;

revoke execute on function public.email_is_taken(text) from public;
grant execute on function public.email_is_taken(text) to anon, authenticated;

-- ---------------------------------------------------------------
-- 5) Food name search before signing in (Step 5, foods to avoid)
-- Only id, English name and Filipino name; at most 30 results; at least 2 letters.
-- ---------------------------------------------------------------
create or replace function public.search_foods_public(p_query text)
returns table (id bigint, name text, alt_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with q as (
    select '%' || replace(replace(replace(trim(p_query), '\', '\\'), '%', '\%'), '_', '\_') || '%' as pattern
    where char_length(trim(coalesce(p_query, ''))) between 2 and 60
  )
  select f.id, f.name, f.alt_name
  from public.foods f, q
  where f.name ilike q.pattern or f.alt_name ilike q.pattern
  order by f.name, f.alt_name nulls first, f.id
  limit 30;
$$;

revoke execute on function public.search_foods_public(text) from public;
grant execute on function public.search_foods_public(text) to anon, authenticated;
