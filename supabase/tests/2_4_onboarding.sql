-- Step 2.4 checks: saving onboarding, goals, dumbbell weights, email check, public food search.
-- Creates pretend users, checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_4_onboarding.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua   uuid := gen_random_uuid();
  ub   uuid := gen_random_uuid();
  uc   uuid := gen_random_uuid();
  n    int;
  m    int;
  ok   boolean;
  msg  text;
  r    record;
  f1   bigint;
  f2   bigint;
  adult date := public.ph_today() - interval '25 years';
begin
  -- ---------- setup ----------
  -- A and B have confirmed emails; C signed up but never entered the code.
  insert into auth.users (instance_id, id, aud, role, email, email_confirmed_at, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"A","contact_number":"09000000000"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub, 'authenticated', 'authenticated', 'test-b@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"B"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', uc, 'authenticated', 'authenticated', 'test-c@fitassist.test', null,
       '{"first_name":"TEST","last_name":"C"}', now(), now());
  select id into f1 from public.foods where fct_id = 'A001';
  select id into f2 from public.foods where fct_id = 'A020';

  -- ---------- acting as TEST A ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  perform public.save_onboarding('male', adult, 170.2, 70.0, 1.55, 'beginner', 'dumbbells', array[2, 5, 10]::numeric[],
    4, 'fat_loss', array['knee', 'waist'], array['eggs', 'dairy'],
    jsonb_build_array(jsonb_build_object('name', ' Sesame ', 'food_ids', jsonb_build_array(f1, f2, f1))));

  select * into r from public.profiles where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Save onboarding fills the profile and marks it done',
    r.sex = 'male' and r.birthdate = adult and r.height_cm = 170.2 and r.activity_factor = 1.55
      and r.fitness_level = 'beginner' and r.equipment = 'dumbbells' and r.dumbbell_weights_kg = array[2, 5, 10]::numeric[]
      and r.days_per_week = 4 and r.goal = 'fat_loss' and r.onboarding_completed,
    r.sex || ' ' || r.height_cm || ' cm ' || r.goal || ' done=' || r.onboarding_completed);
  execute 'set local role authenticated';

  select count(*) into n from public.body_weights where user_id = ua and recorded_on = public.ph_today() and weight_kg = 70.0;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Weight saved for today (Philippine date)', n = 1, n || ' row');
  execute 'set local role authenticated';

  select string_agg(pain_area, ',' order by pain_area) into msg from public.user_pain_areas where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Pain areas saved', msg = 'knee,waist', msg);
  execute 'set local role authenticated';

  select string_agg(coalesce(allergen, 'other:' || other_name), ',' order by coalesce(allergen, 'other:' || other_name)) into msg
  from public.user_allergies where user_id = ua;
  select count(*) into n from public.user_avoided_foods where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Allergies saved; typed name trimmed; foods to avoid saved once each',
    msg = 'dairy,eggs,other:Sesame' and n = 2, msg || ' / ' || n || ' foods');
  execute 'set local role authenticated';

  select * into r from public.get_body_stats();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('BMI from saved answers: 70 kg, 170.2 cm = 24.2 Overweight',
    r.bmi = 24.2 and r.bmi_category = 'Overweight', r.bmi || ' ' || r.bmi_category);
  execute 'set local role authenticated';

  -- Save again (user went Back and changed answers): replaces the old picks.
  perform public.save_onboarding('male', adult, 170.2, 71.5, 1.55, 'beginner', 'bodyweight', array[2, 5]::numeric[],
    4, 'general_fitness', array[]::text[], array[]::text[], '[]'::jsonb);
  select (select count(*) from public.user_pain_areas where user_id = ua)
       + (select count(*) from public.user_allergies where user_id = ua)
       + (select count(*) from public.user_avoided_foods where user_id = ua) into n;
  select * into r from public.profiles where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Saving again replaces picks ("None" = nothing saved); bodyweight clears dumbbells',
    n = 0 and r.equipment = 'bodyweight' and r.dumbbell_weights_kg = '{}' and r.goal = 'general_fitness', n || ' picks left');
  execute 'set local role authenticated';

  select count(*), max(weight_kg) into n, msg from public.body_weights where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Second save the same day replaces today''s weight', n = 1 and msg = '71.5', n || ' row, ' || msg || ' kg');
  execute 'set local role authenticated';

  -- ---------- refused answers (each must leave everything unchanged) ----------
  begin
    perform public.save_onboarding('male', (public.ph_today() - interval '18 years' + interval '1 day')::date, 170, 70, 1.55,
      'beginner', 'bodyweight', null, 4, 'fat_loss', null, null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Under 18 (turns 18 tomorrow) is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    perform public.save_onboarding('male', adult, 170, 70, 1.55, 'beginner', 'bodyweight', null, 4, 'endurance', null, null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Endurance is no longer a goal', ok, msg);
  execute 'set local role authenticated';

  begin
    perform public.save_onboarding('male', adult, 170, 70, 1.55, 'beginner', 'dumbbells', array[]::numeric[], 4, 'fat_loss', null, null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Dumbbells with no weights is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    perform public.save_onboarding('male', adult, 170, 70, 1.55, 'beginner', 'dumbbells', array[5, 5]::numeric[], 4, 'fat_loss', null, null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Same dumbbell weight twice is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    perform public.save_onboarding('male', adult, 170, 70, 1.55, 'beginner', 'dumbbells', array[0.25]::numeric[], 4, 'fat_loss', null, null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Dumbbell under 0.5 kg is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    perform public.save_onboarding('male', adult, 170, 70, 1.55, 'beginner', 'dumbbells', array[101]::numeric[], 4, 'fat_loss', null, null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Dumbbell over 100 kg is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    perform public.save_onboarding('male', adult, 170, 70, 1.55, 'beginner', 'dumbbells',
      (select array_agg(x::numeric) from generate_series(1, 21) x), 4, 'fat_loss', null, null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('More than 20 dumbbell weights is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    perform public.save_onboarding('male', adult, 170, 70, 1.55, 'beginner', 'bodyweight', null, 4, 'fat_loss',
      array['knee', 'elbow_typo'], null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A pain area not on the list is refused (no "Other")', ok, msg);
  execute 'set local role authenticated';

  begin
    perform public.save_onboarding('male', adult, 99, 70, 1.55, 'beginner', 'bodyweight', null, 4, 'fat_loss', null, null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Height under 100 cm is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    perform public.save_onboarding('male', adult, 170, 70, 1.55, 'beginner', 'bodyweight', null, 4, null, null, null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  select * into r from public.profiles where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A missing answer is refused; earlier answers stay as they were',
    ok and r.goal = 'general_fitness' and r.height_cm = 170.2, msg);

  -- ---------- other people ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.save_onboarding('female', adult, 160, 55, 1.2, 'advanced', 'bodyweight', null, 3, 'muscle_gain', null, null, null);
  execute 'reset role';
  select (sex = 'male' and goal = 'general_fitness') into ok from public.profiles where id = ua;
  insert into test_results(test, pass, note) values ('Saving changes only your own account', ok, 'TEST A unchanged after TEST B saved');

  execute 'set local role anon';
  begin
    perform public.save_onboarding('male', adult, 170, 70, 1.55, 'beginner', 'bodyweight', null, 4, 'fat_loss', null, null, null);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in cannot save onboarding', ok, msg);

  -- ---------- daily target with the 3 goals ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into r from public.ensure_daily_target();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Muscle gain target: +250 kcal, protein 1.6 g/kg',
    r.goal_adjustment = 250 and r.protein_per_kg = 1.6, r.goal_adjustment || ' kcal, ' || r.protein_per_kg || ' g/kg');
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into r from public.ensure_daily_target();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('General fitness target: +0 kcal, protein 1.2 g/kg',
    r.goal_adjustment = 0 and r.protein_per_kg = 1.2, r.goal_adjustment || ' kcal, ' || r.protein_per_kg || ' g/kg');

  -- ---------- email check (before signing in) ----------
  execute 'set local role anon';
  ok := public.email_is_taken('test-a@fitassist.test')
    and public.email_is_taken('  TEST-A@FitAssist.test ')
    and not public.email_is_taken('test-nobody@fitassist.test')
    and not public.email_is_taken('test-c@fitassist.test')
    and not public.email_is_taken(repeat('a', 400) || '@fitassist.test');
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Email check: confirmed email = taken (any capitals/spaces); unknown or never-confirmed = free', ok,
    'A taken, nobody free, C (no code) free');

  -- ---------- public food search (before signing in) ----------
  execute 'set local role anon';
  select count(*) into n from public.search_foods_public('rice');
  select count(*) into m from public.search_foods_public('a');
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Food search before sign-in: finds foods, at most 30, needs 2+ letters',
    n between 1 and 30 and m = 0, n || ' for "rice"');

  execute 'set local role anon';
  select count(*) into n from public.search_foods_public('%');
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Food search treats % as a letter, not "everything"', n < 30, n || ' rows');

  execute 'set local role anon';
  begin
    select count(*) into n from public.foods;
    ok := false; msg := n || ' rows seen';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in still cannot read the foods table itself', ok, msg);

  -- ---------- clean up ----------
  delete from auth.users where id in (ua, ub, uc);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.body_weights where user_id in (ua, ub, uc))
       + (select count(*) from public.user_allergies where user_id in (ua, ub, uc)) into n;
  insert into test_results(test, pass, note) values ('Pretend users and their answers cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
