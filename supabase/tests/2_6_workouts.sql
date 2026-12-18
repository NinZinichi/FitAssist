-- Step 2.6 checks: saving a workout with its sets (all or nothing), calories burned (formula 7),
-- the next-routine rule, the weekly limit (rest-day rule, weeks Sunday to Saturday),
-- dumbbell weights, no skipped sets, and no deleting workouts.
-- Creates pretend users, checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_6_workouts.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua    uuid := gen_random_uuid();   -- beginner, bodyweight, 3 days/week, 70 kg
  ub    uuid := gen_random_uuid();   -- intermediate, dumbbells 5 + 10 kg, 7 days/week, 60 kg
  uc    uuid := gen_random_uuid();   -- no fitness answers yet
  today date := public.ph_today();
  pw    date;                         -- last week's Sunday
  w2    date;                         -- the Sunday two weeks ago
  w3    date;                         -- the Sunday three weeks ago
  rb1   bigint;                       -- beginner bodyweight routine
  ri1   bigint;                       -- intermediate dumbbells day 1
  ri2   bigint;                       -- intermediate dumbbells day 2
  s_rb1 jsonb;                        -- one set of every exercise in rb1
  s_ri1 jsonb;
  s_ri2 jsonb;
  lines int;
  logv  public.workout_logs;
  n     int;
  ok    boolean;
  msg   text;
  d     date;
begin
  pw := today - extract(dow from today)::int - 7;
  w2 := pw - 7;
  w3 := pw - 14;
  select id into rb1 from public.routines where fitness_level = 'beginner' and equipment = 'bodyweight' and day_number = 1;
  select id into ri1 from public.routines where fitness_level = 'intermediate' and equipment = 'dumbbells' and day_number = 1;
  select id into ri2 from public.routines where fitness_level = 'intermediate' and equipment = 'dumbbells' and day_number = 2;
  select count(*) into lines from public.routine_exercises where routine_id = rb1;

  -- Sets as the app sends them: position, set number, routine line, reps/seconds, dumbbell (5 kg) when needed.
  select jsonb_agg(jsonb_build_object('position', x.position, 'set_number', 1, 'routine_exercise_id', x.id,
           'actual_value', 10, 'dumbbell_kg', case when e.uses_dumbbell then 5 end) order by x.position)
    into s_rb1 from public.routine_exercises x join public.exercises e on e.id = x.exercise_id where x.routine_id = rb1;
  select jsonb_agg(jsonb_build_object('position', x.position, 'set_number', 1, 'routine_exercise_id', x.id,
           'actual_value', 10, 'dumbbell_kg', case when e.uses_dumbbell then 5 end) order by x.position)
    into s_ri1 from public.routine_exercises x join public.exercises e on e.id = x.exercise_id where x.routine_id = ri1;
  select jsonb_agg(jsonb_build_object('position', x.position, 'set_number', 1, 'routine_exercise_id', x.id,
           'actual_value', 10, 'dumbbell_kg', case when e.uses_dumbbell then 5 end) order by x.position)
    into s_ri2 from public.routine_exercises x join public.exercises e on e.id = x.exercise_id where x.routine_id = ri2;

  -- ---------- setup ----------
  insert into auth.users (instance_id, id, aud, role, email, email_confirmed_at, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub, 'authenticated', 'authenticated', 'test-b@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"B"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', uc, 'authenticated', 'authenticated', 'test-c@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"C"}', now(), now());
  update public.profiles set sex = 'male', birthdate = (today - interval '25 years')::date, height_cm = 170,
    activity_factor = 1.55, goal = 'fat_loss', fitness_level = 'beginner', equipment = 'bodyweight', days_per_week = 3
  where id = ua;
  update public.profiles set sex = 'female', birthdate = (today - interval '30 years')::date, height_cm = 160,
    activity_factor = 1.375, goal = 'general_fitness', fitness_level = 'intermediate', equipment = 'dumbbells',
    dumbbell_weights_kg = '{5,10}', days_per_week = 7
  where id = ub;
  insert into public.body_weights (user_id, weight_kg, recorded_on) values
    (ua, 70, today - 40), (ub, 60, today - 40), (uc, 80, today - 40);

  -- ================= TEST A: beginner, 3 days/week =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  -- last week's Sunday, 10:00 to 10:30 Philippine time
  select * into logv from public.save_workout(rb1,
    (pw + time '10:00') at time zone 'Asia/Manila', (pw + time '10:30') at time zone 'Asia/Manila', s_rb1);
  select count(*) into n from public.workout_sets where workout_log_id = logv.id;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('save_workout saves the workout and every set together',
    n = lines and logv.logged_date = pw, n || ' of ' || lines || ' sets, date ' || logv.logged_date);
  insert into test_results(test, pass, note) values ('30 min bodyweight at 70 kg = 3.0 × 70 × 0.5 = 105 kcal (formula 7)',
    logv.met = 3.0 and logv.weight_kg = 70 and logv.hours_counted = 0.5 and logv.calories_burned = 105,
    logv.calories_burned || ' kcal');

  select string_agg(exercise_name, ',') into msg from public.workout_sets where workout_log_id = logv.id and position = 1;
  insert into test_results(test, pass, note) values ('Sets keep a copy of the exercise name', msg is not null, msg);

  -- The workout's date is the Philippine date of Workout Complete: 23:50 Saturday (Manila) to 00:10 Sunday.
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into logv from public.save_workout(rb1,
    (w3 + 6 + time '23:50') at time zone 'Asia/Manila', (w3 + 7 + time '00:10') at time zone 'Asia/Manila', s_rb1);
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Date = Philippine date of Workout Complete (00:10 Sunday)',
    logv.logged_date = w3 + 7, logv.logged_date::text);

  -- Two more last week (Monday, Tuesday) = 3 of 3, then Wednesday is a rest day.
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.save_workout(rb1, (pw + 1 + time '18:00') at time zone 'Asia/Manila',
    (pw + 1 + time '18:40') at time zone 'Asia/Manila', s_rb1);
  begin
    perform public.save_workout(rb1, (pw + 2 + time '18:00') at time zone 'Asia/Manila',
      (pw + 2 + time '18:40') at time zone 'Asia/Manila', s_rb1);
    msg := 'saved';
  exception when others then msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Weekly limit: 3rd workout of the week (3 days/week) is allowed',
    msg = 'saved', msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (pw + 3 + time '18:00') at time zone 'Asia/Manila',
      (pw + 3 + time '18:40') at time zone 'Asia/Manila', s_rb1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'Weekly workout limit reached'; msg := sqlerrm;
  end;
  select count(*) into n from public.workout_logs where user_id = ua and logged_date between pw and pw + 6;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Weekly limit: a 4th workout that week is refused (rest day)',
    ok and n = 3, msg || '; ' || n || ' that week');

  -- A new week (this week) starts at 0 again.
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, now() - interval '40 minutes', now(), s_rb1);
    msg := 'saved';
  exception when others then msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A new week (Sunday) starts again: workout today is allowed',
    msg = 'saved', msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, now() - interval '20 minutes', now(), s_rb1);
    ok := false; msg := 'saved';
  exception when unique_violation then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Still one workout per day through save_workout', ok, msg);

  -- All or nothing: a set with 0 reps (no skipping) stops the whole save.
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.workout_logs where user_id = ua;
  begin
    perform public.save_workout(rb1, (w2 + 3 + time '08:00') at time zone 'Asia/Manila',
      (w2 + 3 + time '08:30') at time zone 'Asia/Manila',
      jsonb_set(s_rb1, '{0,actual_value}', '0'));
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  select count(*) - n into n from public.workout_logs where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A 0-rep set is refused and nothing is half-saved (no skips)',
    ok and n = 0, msg || '; ' || n || ' new logs');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (w2 + 3 + time '08:00') at time zone 'Asia/Manila',
      (w2 + 3 + time '08:30') at time zone 'Asia/Manila', s_ri1);
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Sets from another routine are refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (w2 + 3 + time '08:00') at time zone 'Asia/Manila',
      (w2 + 3 + time '08:30') at time zone 'Asia/Manila', '[]'::jsonb);
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A workout with no sets is refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri1, (w2 + 3 + time '08:00') at time zone 'Asia/Manila',
      (w2 + 3 + time '08:30') at time zone 'Asia/Manila', s_ri1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'This is not your next routine'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another level''s routine is refused', ok, msg);

  -- No deleting workouts (Allen, 2026-12-18).
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    delete from public.workout_logs where user_id = ua;
    get diagnostics n = row_count;
    ok := n = 0; msg := n || ' deleted';
  exception when insufficient_privilege then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  select count(*) into n from public.workout_logs where user_id = ua;
  insert into test_results(test, pass, note) values ('Users cannot delete their workouts', ok and n = 5, msg || '; ' || n || ' kept');

  -- ================= TEST C: no fitness answers =================
  perform set_config('request.jwt.claims', json_build_object('sub', uc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, now() - interval '30 minutes', now(), s_rb1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'Finish your fitness profile first'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('No workout before the fitness profile is filled in', ok, msg);

  -- ================= TEST B: intermediate dumbbells, 7 days/week =================
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into logv from public.save_workout(ri1, (w2 + time '07:00') at time zone 'Asia/Manila',
    (w2 + time '07:45') at time zone 'Asia/Manila', s_ri1);
  select next_routine_day into n from public.profiles where id = ub;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('45 min dumbbells at 60 kg = 3.5 × 60 × 0.75 = 157.5 kcal',
    logv.met = 3.5 and logv.calories_burned = 157.5, logv.calories_burned || ' kcal');
  insert into test_results(test, pass, note) values ('After Routine 1 the next is Routine 2', n = 2, 'next ' || n);

  select count(*), min(dumbbell_kg) into n, msg from public.workout_sets
  where workout_log_id = logv.id and dumbbell_kg is not null;
  insert into test_results(test, pass, note) values ('Dumbbell weight saved on dumbbell sets', n > 0 and msg = '5.00',
    n || ' sets at ' || coalesce(msg, '-') || ' kg');

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri1, (w2 + 1 + time '07:00') at time zone 'Asia/Manila',
      (w2 + 1 + time '07:45') at time zone 'Asia/Manila', s_ri1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'This is not your next routine'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Routine 1 again is refused (Routine 2 is next)', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri2, (w2 + 1 + time '07:00') at time zone 'Asia/Manila',
      (w2 + 1 + time '07:45') at time zone 'Asia/Manila',
      (select jsonb_agg(case when s ->> 'dumbbell_kg' is null then s else jsonb_set(s, '{dumbbell_kg}', '7') end)
       from jsonb_array_elements(s_ri2) s));
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'Pick one of your own dumbbells'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A dumbbell the user does not own (7 kg) is refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri2, (w2 + 1 + time '07:00') at time zone 'Asia/Manila',
      (w2 + 1 + time '07:45') at time zone 'Asia/Manila',
      (select jsonb_agg(s - 'dumbbell_kg') from jsonb_array_elements(s_ri2) s));
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'Pick one of your own dumbbells'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A dumbbell set without a weight is refused', ok, msg);

  -- 7 days/week: every day of that week can have a workout (no rest days). Routines go 2, 1, 2, 1, 2, 1.
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    for i in 1..6 loop
      d := w2 + i;
      perform public.save_workout(case when i % 2 = 1 then ri2 else ri1 end,
        (d + time '07:00') at time zone 'Asia/Manila', (d + time '07:45') at time zone 'Asia/Manila',
        case when i % 2 = 1 then s_ri2 else s_ri1 end);
    end loop;
    msg := 'saved';
  exception when others then msg := sqlerrm;
  end;
  select count(*) into n from public.workout_logs where user_id = ub and logged_date between w2 and w2 + 6;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('7 days/week: 7 workouts in one week are allowed (no rest days)',
    n = 7, msg || '; ' || n || ' that week');

  select next_routine_day into n from public.profiles where id = ub;
  insert into test_results(test, pass, note) values ('Routine position moves 1 → 2 → 1 → ... (after 7: Routine 2)',
    n = 2, 'next ' || n);

  -- ---------- clean up ----------
  delete from auth.users where id in (ua, ub, uc);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.workout_logs where user_id in (ua, ub, uc))
       + (select count(*) from public.workout_sets where user_id in (ua, ub, uc))
       + (select count(*) from public.body_weights where user_id in (ua, ub, uc)) into n;
  insert into test_results(test, pass, note) values ('Pretend users and their data cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
