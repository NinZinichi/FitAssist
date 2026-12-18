-- Step 1.8 checks: food logs, workout logs and sets, routine position, daily targets.
-- Creates pretend users (and one TEST food), checks while acting as them, then deletes them.
-- Everything runs in one go: if anything breaks, nothing is kept.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/1_8_logs_and_targets.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua    uuid := gen_random_uuid();
  ub    uuid := gen_random_uuid();
  adm   uuid := gen_random_uuid();
  today date := public.ph_today();
  a001  bigint;
  tfood bigint;
  rb    bigint;   -- beginner bodyweight routine
  rad1  bigint;   -- advanced dumbbells day 1
  line1 bigint;   -- beginner bodyweight line 1 (Bodyweight Squat)
  squat bigint;
  wa    bigint;   -- TEST A's workout
  wb    bigint;   -- TEST B's workout
  fl    bigint;   -- a food log
  fl2   bigint;
  n     int;
  ok    boolean;
  msg   text;
  t     record;
  v     numeric;
begin
  select id into a001 from public.foods where fct_id = 'A001';
  select id into rb   from public.routines where fitness_level = 'beginner' and equipment = 'bodyweight' and day_number = 1;
  select id into rad1 from public.routines where fitness_level = 'advanced' and equipment = 'dumbbells' and day_number = 1;
  select id into line1 from public.routine_exercises where routine_id = rb and position = 1;
  select id into squat from public.exercises where name = 'Bodyweight Squat';

  -- ---------- setup (like onboarding) ----------
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub,  'authenticated', 'authenticated', 'test-b@fitassist.test',
       '{"first_name":"TEST","last_name":"B"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  -- TEST A = the spec's worked example: male, 25 y, 170 cm, 70 kg, activity 1.55, fat loss.
  update public.profiles set sex = 'male', birthdate = (today - interval '25 years')::date, height_cm = 170,
    activity_factor = 1.55, goal = 'fat_loss', fitness_level = 'beginner', equipment = 'bodyweight' where id = ua;
  insert into public.body_weights (user_id, weight_kg, recorded_on) values (ua, 70, today - 3);

  -- TEST B: female, 30 y, 170 cm, 45 kg (BMI 15.6), activity 1.725, fat loss, advanced dumbbells.
  update public.profiles set sex = 'female', birthdate = (today - interval '30 years')::date, height_cm = 170,
    activity_factor = 1.725, goal = 'fat_loss', fitness_level = 'advanced', equipment = 'dumbbells', dumbbell_weights_kg = '{5,10}' where id = ub;
  insert into public.body_weights (user_id, weight_kg, recorded_on) values (ub, 45, today);

  -- ================= DAILY TARGETS =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into t from public.ensure_daily_target();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Worked example (SPEC 6): BMR 1,642.5; 2,046 kcal; P 112; F 57; C 272',
    t.bmr = 1642.5 and round(t.calories) = 2046 and round(t.protein_g) = 112 and round(t.fat_g) = 57 and round(t.carbs_g) = 272
    and t.age = 25 and t.goal_adjustment = -500,
    'BMR ' || t.bmr || ', TDEE ' || round(t.tdee, 3) || ', ' || round(t.calories) || ' kcal, P ' || round(t.protein_g)
    || ', F ' || round(t.fat_g) || ', C ' || round(t.carbs_g));

  -- a past day's target (made earlier, as if the app was opened yesterday; he was 24 then)
  perform public.compute_daily_target(ua, today - 1, true);
  select calories into v from public.daily_targets where user_id = ua and target_date = today - 1;

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.body_weights (user_id, weight_kg, recorded_on) values (ua, 72, today);
  select * into t from public.ensure_daily_target();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Same-day weight change updates today''s target (72 kg → protein 115.2)',
    t.weight_kg = 72 and t.protein_g = 115.2, t.weight_kg || ' kg, protein ' || t.protein_g);

  select * into t from public.daily_targets where user_id = ua and target_date = today - 1;
  insert into test_results(test, pass, note) values ('Yesterday''s target did not change (still 70 kg, age 24, same calories)',
    t.weight_kg = 70 and t.age = 24 and t.calories = v,
    t.weight_kg || ' kg, age ' || t.age || ', ' || round(t.calories) || ' kcal (was ' || round(v) || ')');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.profiles set goal = 'muscle_gain' where id = ua;
  execute 'reset role';
  select * into t from public.daily_targets where user_id = ua and target_date = today;
  insert into test_results(test, pass, note) values ('Same-day goal change updates today''s target (+250)',
    t.goal = 'muscle_gain' and t.goal_adjustment = 250 and t.calories = t.tdee + 250,
    t.goal || ', ' || round(t.calories) || ' kcal');
  select * into t from public.daily_targets where user_id = ua and target_date = today - 1;
  insert into test_results(test, pass, note) values ('Yesterday still says fat loss', t.goal = 'fat_loss', t.goal);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    update public.daily_targets set calories = 5000 where user_id = ua;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot type over a target', ok, msg);

  -- TEST B: BMI under 18.5 → no deficit
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into t from public.ensure_daily_target();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('BMI under 18.5: no deficit even on fat loss',
    t.bmi = 15.6 and t.goal_adjustment = 0 and t.calories = t.tdee,
    'BMI ' || t.bmi || ', BMR ' || t.bmr || ', ' || round(t.calories) || ' kcal');

  -- TEST B: 60 kg, activity 1.2 → TDEE − 500 would be below BMR → calories = BMR
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.body_weights set weight_kg = 60 where user_id = ub and recorded_on = today;
  update public.profiles set activity_factor = 1.2 where id = ub;
  execute 'reset role';
  select * into t from public.daily_targets where user_id = ub and target_date = today;
  insert into test_results(test, pass, note) values ('Never below BMR (1,351.5)',
    t.bmr = 1351.5 and t.calories = 1351.5 and t.tdee - 500 < t.bmr,
    'BMR ' || t.bmr || ', TDEE−500 = ' || round(t.tdee - 500, 1) || ', calories ' || t.calories);

  -- ================= FOOD LOGS =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.food_logs (food_id, grams) values (a001, 150) returning id into fl;
  select * into t from public.food_logs where id = fl;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Food log: 150 g of A001 = 535.5 kcal, 116.25 g carbs (formula 6)',
    t.energy_kcal = 535.5 and t.carbs_g = 116.25 and t.protein_g = 12.45 and t.fiber_g = 6.75
    and t.food_name = 'Corn grits, white' and t.logged_date = today and t.user_id = ua,
    t.food_name || ': ' || t.energy_kcal || ' kcal, C ' || t.carbs_g || ', P ' || t.protein_g);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.food_logs (food_id, grams, kcal_per_100) values (a001, 100, 1);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot type the nutrient values', ok, msg);

  -- the admin changes the food later; the log keeps its copy
  update public.foods set energy_kcal = 999 where id = a001;
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.food_logs set grams = 200 where id = fl;
  select energy_kcal into v from public.food_logs where id = fl;
  execute 'reset role';
  update public.foods set energy_kcal = 357.0 where id = a001;   -- put it back
  insert into test_results(test, pass, note) values ('Food changed later: log keeps its copy; editing grams uses it (200 g = 714 kcal)',
    v = 714, v || ' kcal');

  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g)
  values ('TEST food to delete', 'T', 200, 10, 5, 20) returning id into tfood;
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.food_logs (food_id, grams) values (tfood, 50) returning id into fl2;
  execute 'reset role';
  delete from public.foods where id = tfood;
  select * into t from public.food_logs where id = fl2;
  insert into test_results(test, pass, note) values ('Deleting a food keeps the log (food link becomes empty)',
    t.food_id is null and t.energy_kcal = 100 and t.food_name = 'TEST food to delete',
    coalesce(t.food_id::text, 'empty') || ', ' || t.energy_kcal || ' kcal');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.food_logs (food_id, grams, logged_date) values (a001, 100, today + 1);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Logging food for a future date is refused', ok, msg);

  -- ---------- rice in cups (A020: 1 cup = 155.04 g = 200 kcal) ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.food_logs (food_id, cups) values ((select id from public.foods where fct_id = 'A020'), 1.5)
  returning id into fl2;
  select * into t from public.food_logs where id = fl2;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('1.5 cups of white rice = 232.56 g = 300 kcal',
    t.grams = 232.56 and round(t.energy_kcal) = 300 and t.cups = 1.5,
    t.cups || ' cups = ' || t.grams || ' g, ' || round(t.energy_kcal, 1) || ' kcal');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.food_logs set cups = 2 where id = fl2;
  select * into t from public.food_logs where id = fl2;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Editing cups to 2 works the grams out again (310.08 g, 400 kcal)',
    t.grams = 310.08 and round(t.energy_kcal) = 400, t.grams || ' g, ' || round(t.energy_kcal, 1) || ' kcal');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.food_logs set grams = 100 where id = fl2;
  select * into t from public.food_logs where id = fl2;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Editing the grams instead turns the log into grams (cups empty)',
    t.grams = 100 and t.cups is null and t.energy_kcal = 129,
    t.grams || ' g, cups ' || coalesce(t.cups::text, 'empty') || ', ' || t.energy_kcal || ' kcal');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.food_logs (food_id, cups) values (a001, 1);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  delete from public.food_logs where id = fl2;   -- keep TEST A's log count as before
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Cups on a food with no cup weight (A001) are refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.food_logs where user_id = ua;
  update public.food_logs set grams = 1 where user_id = ua;
  delete from public.food_logs where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user cannot see, edit or delete TEST A''s food logs',
    n = 0 and (select grams from public.food_logs where id = fl) = 200 and (select count(*) from public.food_logs where user_id = ua) = 2,
    n || ' seen; logs unchanged');

  -- ================= WORKOUTS =================
  select next_routine_day into n from public.profiles where id = ua;
  insert into test_results(test, pass, note) values ('A new user starts at Routine 1', n = 1, 'next day ' || n);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.workout_logs (routine_id, started_at, completed_at)
  values (rb, now() - interval '45 minutes', now()) returning id into wa;
  select * into t from public.workout_logs where id = wa;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Workout: 45 min bodyweight at 72 kg = 3.0 × 72 × 0.75 = 162 kcal (formula 7)',
    t.met = 3.0 and t.weight_kg = 72 and t.hours_counted = 0.75 and t.calories_burned = 162 and t.logged_date = today
    and t.fitness_level = 'beginner' and t.equipment = 'bodyweight',
    'MET ' || t.met || ', ' || t.weight_kg || ' kg, ' || t.hours_counted || ' h, ' || t.calories_burned || ' kcal');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.workout_sets (workout_log_id, position, set_number, exercise_id, routine_exercise_id, actual_value)
  values (wa, 1, 1, squat, line1, 11);
  select * into t from public.workout_sets where workout_log_id = wa;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Set saved with copies of the exercise name and target',
    t.exercise_name = 'Bodyweight Squat' and t.target_min = 12 and t.target_max = 12 and t.unit = 'reps' and t.actual_value = 11,
    t.exercise_name || ': did ' || t.actual_value || ' of ' || t.target_min || ' ' || t.unit);

  update public.exercises set name = 'TEST renamed squat' where id = squat;
  select exercise_name into msg from public.workout_sets where workout_log_id = wa;
  update public.exercises set name = 'Bodyweight Squat' where id = squat;   -- put it back
  insert into test_results(test, pass, note) values ('Renaming an exercise later does not change old sets', msg = 'Bodyweight Squat', msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.workout_sets (workout_log_id, position, set_number, exercise_id, actual_value, dumbbell_kg)
    values (wa, 1, 2, squat, 12, 5);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Dumbbell weight on a bodyweight exercise is refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.workout_logs (routine_id, started_at, completed_at) values (rb, now() - interval '30 minutes', now());
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Only one completed workout per day', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.workout_logs (routine_id, started_at, completed_at, met)
    values (rb, now() - interval '2 days 1 hour', now() - interval '2 days', 99);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot type MET or calories burned', ok, msg);

  -- TEST B: 10 hours open → only 3 hours counted (decided 2026-12-17)
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.workout_logs (routine_id, started_at, completed_at)
  values (rad1, now() - interval '10 hours', now()) returning id into wb;
  select * into t from public.workout_logs where id = wb;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('10 hours open: calories use 3 hours max (3.5 × 60 × 3 = 630); real times kept',
    t.hours_counted = 3 and t.calories_burned = 630 and t.completed_at - t.started_at = interval '10 hours',
    t.hours_counted || ' h counted, ' || t.calories_burned || ' kcal, real ' || (t.completed_at - t.started_at));

  select next_routine_day into n from public.profiles where id = ub;
  insert into test_results(test, pass, note) values ('After Advanced Day 1 the next routine is Day 2', n = 2, 'next day ' || n);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.profiles set equipment = 'bodyweight' where id = ub;
  execute 'reset role';
  select next_routine_day into n from public.profiles where id = ub;
  insert into test_results(test, pass, note) values ('Changing equipment keeps the position (still Day 2)', n = 2, 'next day ' || n);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.profiles set fitness_level = 'intermediate' where id = ub;
  execute 'reset role';
  select next_routine_day into n from public.profiles where id = ub;
  insert into test_results(test, pass, note) values ('Changing fitness level restarts at Routine 1', n = 1, 'next day ' || n);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    update public.profiles set next_routine_day = 3 where id = ub;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot set the routine position directly', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select (select count(*) from public.workout_logs where user_id = ua)
       + (select count(*) from public.workout_sets where user_id = ua)
       + (select count(*) from public.daily_targets where user_id = ua) into n;
  begin
    insert into public.workout_sets (workout_log_id, user_id, position, set_number, exercise_id, actual_value)
    values (wa, ub, 1, 3, squat, 12);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user cannot see TEST A''s workouts or targets', n = 0, n || ' rows seen');
  insert into test_results(test, pass, note) values ('Another user cannot add sets to TEST A''s workout', ok, msg);

  -- ================= ADMIN =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select (select count(*) from public.food_logs where user_id = ua)
       + (select count(*) from public.workout_logs where user_id = ua)
       + (select count(*) from public.workout_sets where user_id = ua)
       + (select count(*) from public.daily_targets where user_id = ua) into n;
  begin
    insert into public.food_logs (user_id, food_id, grams) values (ua, a001, 100);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Admin can read TEST A''s logs and targets', n = 2 + 1 + 1 + 2, n || ' rows');
  insert into test_results(test, pass, note) values ('Admin cannot add logs for a user', ok, msg);

  -- ================= NOT SIGNED IN =================
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  begin
    select count(*) into n from public.food_logs;
    ok := (n = 0); msg := n || ' rows seen';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in cannot read logs', ok, msg);

  -- ================= DELETE ACCOUNT =================
  delete from auth.users where id = ua;
  select (select count(*) from public.food_logs where user_id = ua)
       + (select count(*) from public.workout_logs where user_id = ua)
       + (select count(*) from public.workout_sets where user_id = ua)
       + (select count(*) from public.daily_targets where user_id = ua) into n;
  insert into test_results(test, pass, note) values ('Deleting an account removes its logs, sets and targets', n = 0, n || ' left');

  -- ---------- clean up ----------
  delete from auth.users where id in (ub, adm);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.foods where name like 'TEST%')
       + (select count(*) from public.exercises where name like 'TEST%')
       + (select count(*) from public.foods where fct_id = 'A001' and energy_kcal <> 357.0) into n;
  insert into test_results(test, pass, note) values ('Pretend users and TEST data cleaned up; A001 and squat put back', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
