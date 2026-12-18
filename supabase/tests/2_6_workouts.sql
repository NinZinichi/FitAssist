-- Step 2.6 checks: the weekly schedule (Allen's table, 2026-12-18), saving a workout with its sets
-- (all or nothing), calories burned (formula 7), rest days, the day a workout counts for (the day it
-- was started), dumbbell weights, no skipped sets, and no deleting workouts.
-- Uses a fixed week (Monday two weeks ago), so the result does not depend on today's weekday.
-- Creates pretend users, checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_6_workouts.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua    uuid := gen_random_uuid();   -- beginner, bodyweight, 3 days/week (Mon, Wed, Fri), 70 kg
  ub    uuid := gen_random_uuid();   -- intermediate, dumbbells 5 + 10 kg, 4 days/week, 60 kg
  uc    uuid := gen_random_uuid();   -- no fitness answers yet
  ud    uuid := gen_random_uuid();   -- advanced, bodyweight, 7 days/week
  today date := public.ph_today();
  mon   date;                         -- Monday two weeks ago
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
  plan  int;
  rid   bigint;
begin
  mon := today - (extract(isodow from today)::int - 1) - 14;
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

  -- ================= THE SCHEDULE =================
  select count(*) into n from public.workout_schedule;
  select count(*) into plan from (
    select fitness_level, days_per_week from public.workout_schedule
    group by 1, 2 having count(*) = 7 and count(day_number) = days_per_week) x;
  insert into test_results(test, pass, note) values ('Schedule: 15 plans x 7 days, each with exactly "days per week" training days',
    n = 105 and plan = 15, n || ' rows, ' || plan || ' plans right');

  select count(*) into n from public.workout_schedule s
  where s.day_number is not null and (
    not exists (select 1 from public.routines r where r.fitness_level = s.fitness_level and r.equipment = 'bodyweight' and r.day_number = s.day_number)
    or not exists (select 1 from public.routines r where r.fitness_level = s.fitness_level and r.equipment = 'dumbbells' and r.day_number = s.day_number));
  insert into test_results(test, pass, note) values ('Every planned routine exists for bodyweight and for dumbbells',
    n = 0, n || ' missing');

  select string_agg(coalesce('R' || day_number, 'Rest'), ' ' order by weekday) into msg
  from public.workout_schedule where fitness_level = 'intermediate' and days_per_week = 3;
  insert into test_results(test, pass, note) values ('Intermediate 3 days = Mon R1, Wed R2, Fri R1 (Allen''s table)',
    msg = 'R1 Rest R2 Rest R1 Rest Rest', msg);
  select string_agg(coalesce('R' || day_number, 'Rest'), ' ' order by weekday) into msg
  from public.workout_schedule where fitness_level = 'advanced' and days_per_week = 4;
  insert into test_results(test, pass, note) values ('Advanced 4 days = R1 R2 Rest R3 R1 Rest Rest (Allen''s table)',
    msg = 'R1 R2 Rest R3 R1 Rest Rest', msg);

  -- ---------- setup ----------
  insert into auth.users (instance_id, id, aud, role, email, email_confirmed_at, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub, 'authenticated', 'authenticated', 'test-b@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"B"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', uc, 'authenticated', 'authenticated', 'test-c@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"C"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ud, 'authenticated', 'authenticated', 'test-d@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"D"}', now(), now());
  update public.profiles set sex = 'male', birthdate = (today - interval '25 years')::date, height_cm = 170,
    activity_factor = 1.55, goal = 'fat_loss', fitness_level = 'beginner', equipment = 'bodyweight', days_per_week = 3
  where id = ua;
  update public.profiles set sex = 'female', birthdate = (today - interval '30 years')::date, height_cm = 160,
    activity_factor = 1.375, goal = 'general_fitness', fitness_level = 'intermediate', equipment = 'dumbbells',
    dumbbell_weights_kg = '{5,10}', days_per_week = 4
  where id = ub;
  update public.profiles set sex = 'male', birthdate = (today - interval '28 years')::date, height_cm = 175,
    activity_factor = 1.725, goal = 'muscle_gain', fitness_level = 'advanced', equipment = 'bodyweight', days_per_week = 7
  where id = ud;
  insert into public.body_weights (user_id, weight_kg, recorded_on) values
    (ua, 70, today - 40), (ub, 60, today - 40), (uc, 80, today - 40), (ud, 75, today - 40);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.workout_schedule;
  begin
    update public.workout_schedule set day_number = null where fitness_level = 'beginner';
    get diagnostics plan = row_count;
    ok := plan = 0; msg := plan || ' changed';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Users can read the schedule but not change it', n = 105 and ok, n || ' read; ' || msg);

  -- ================= TEST A: beginner, 3 days/week (Mon, Wed, Fri) =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into logv from public.save_workout(rb1,
    (mon + time '10:00') at time zone 'Asia/Manila', (mon + time '10:30') at time zone 'Asia/Manila', s_rb1);
  select count(*) into n from public.workout_sets where workout_log_id = logv.id;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Monday (training day): the workout and every set are saved together',
    n = lines and logv.logged_date = mon, n || ' of ' || lines || ' sets, date ' || logv.logged_date);
  insert into test_results(test, pass, note) values ('30 min bodyweight at 70 kg = 3.0 × 70 × 0.5 = 105 kcal (formula 7)',
    logv.met = 3.0 and logv.weight_kg = 70 and logv.hours_counted = 0.5 and logv.calories_burned = 105,
    logv.calories_burned || ' kcal');

  select string_agg(exercise_name, ',') into msg from public.workout_sets where workout_log_id = logv.id and position = 1;
  insert into test_results(test, pass, note) values ('Sets keep a copy of the exercise name', msg is not null, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (mon + 1 + time '18:00') at time zone 'Asia/Manila',
      (mon + 1 + time '18:40') at time zone 'Asia/Manila', s_rb1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'This is a rest day'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Tuesday is a rest day for 3 days/week: refused', ok, msg);

  -- Started Wednesday 23:50 (training day), finished Thursday 00:10 (rest day): counts for Wednesday.
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    select * into logv from public.save_workout(rb1,
      (mon + 2 + time '23:50') at time zone 'Asia/Manila', (mon + 3 + time '00:10') at time zone 'Asia/Manila', s_rb1);
    ok := logv.logged_date = mon + 2; msg := logv.logged_date::text;
  exception when others then ok := false; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Wed 23:50 → Thu 00:10 counts for Wednesday (the day it was started)', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (mon + time '19:00') at time zone 'Asia/Manila',
      (mon + time '19:20') at time zone 'Asia/Manila', s_rb1);
    ok := false; msg := 'saved';
  exception when unique_violation then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Still one workout per day (second one on Monday refused)', ok, msg);

  -- All or nothing: a set with 0 reps (no skipping) stops the whole save. (Friday is a training day.)
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.workout_logs where user_id = ua;
  begin
    perform public.save_workout(rb1, (mon + 4 + time '08:00') at time zone 'Asia/Manila',
      (mon + 4 + time '08:30') at time zone 'Asia/Manila',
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
    perform public.save_workout(rb1, (mon + 4 + time '08:00') at time zone 'Asia/Manila',
      (mon + 4 + time '08:30') at time zone 'Asia/Manila', s_ri1);
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Sets from another routine are refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (mon + 4 + time '08:00') at time zone 'Asia/Manila',
      (mon + 4 + time '08:30') at time zone 'Asia/Manila', '[]'::jsonb);
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A workout with no sets is refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri1, (mon + 4 + time '08:00') at time zone 'Asia/Manila',
      (mon + 4 + time '08:30') at time zone 'Asia/Manila', s_ri1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'This routine is not in your program'; msg := sqlerrm;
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
  insert into test_results(test, pass, note) values ('Users cannot delete their workouts', ok and n = 2, msg || '; ' || n || ' kept');

  -- ================= TEST C: no fitness answers =================
  perform set_config('request.jwt.claims', json_build_object('sub', uc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (mon + time '10:00') at time zone 'Asia/Manila',
      (mon + time '10:30') at time zone 'Asia/Manila', s_rb1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'Finish your fitness profile first'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('No workout before the fitness profile is filled in', ok, msg);

  -- ================= TEST B: intermediate dumbbells, 4 days/week (Mon R1, Tue R2, Thu R1, Fri R2) =================
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into logv from public.save_workout(ri1, (mon + time '07:00') at time zone 'Asia/Manila',
    (mon + time '07:45') at time zone 'Asia/Manila', s_ri1);
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Monday Routine 1: 45 min dumbbells at 60 kg = 3.5 × 60 × 0.75 = 157.5 kcal',
    logv.met = 3.5 and logv.calories_burned = 157.5, logv.calories_burned || ' kcal');

  select count(*), min(dumbbell_kg) into n, msg from public.workout_sets
  where workout_log_id = logv.id and dumbbell_kg is not null;
  insert into test_results(test, pass, note) values ('Dumbbell weight saved on dumbbell sets', n > 0 and msg = '5.00',
    n || ' sets at ' || coalesce(msg, '-') || ' kg');

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri1, (mon + 1 + time '07:00') at time zone 'Asia/Manila',
      (mon + 1 + time '07:45') at time zone 'Asia/Manila', s_ri1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'This is not the routine for this day'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Tuesday is Routine 2: Routine 1 is refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri2, (mon + 1 + time '07:00') at time zone 'Asia/Manila',
      (mon + 1 + time '07:45') at time zone 'Asia/Manila',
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
    perform public.save_workout(ri2, (mon + 1 + time '07:00') at time zone 'Asia/Manila',
      (mon + 1 + time '07:45') at time zone 'Asia/Manila',
      (select jsonb_agg(s - 'dumbbell_kg') from jsonb_array_elements(s_ri2) s));
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'Pick one of your own dumbbells'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A dumbbell set without a weight is refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri2, (mon + 1 + time '07:00') at time zone 'Asia/Manila',
      (mon + 1 + time '07:45') at time zone 'Asia/Manila', s_ri2);
    msg := 'saved';
  exception when others then msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Tuesday Routine 2 with own dumbbells is saved', msg = 'saved', msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri1, (mon + 2 + time '07:00') at time zone 'Asia/Manila',
      (mon + 2 + time '07:45') at time zone 'Asia/Manila', s_ri1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'This is a rest day'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Wednesday is a rest day for Intermediate 4 days: refused', ok, msg);

  -- Changing days per week applies from then on: at 6 days/week Wednesday is Routine 1.
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.profiles set days_per_week = 6 where id = ub;
  begin
    perform public.save_workout(ri1, (mon + 2 + time '07:00') at time zone 'Asia/Manila',
      (mon + 2 + time '07:45') at time zone 'Asia/Manila', s_ri1);
    msg := 'saved';
  exception when others then msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('After changing to 6 days/week, Wednesday Routine 1 is allowed',
    msg = 'saved', msg);

  -- ================= TEST D: advanced bodyweight, 7 days/week (no rest days) =================
  perform set_config('request.jwt.claims', json_build_object('sub', ud, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  msg := '';
  begin
    for i in 0..6 loop
      d := mon + i;
      select day_number into plan from public.workout_schedule
      where fitness_level = 'advanced' and days_per_week = 7 and weekday = i + 1;
      select id into rid from public.routines
      where fitness_level = 'advanced' and equipment = 'bodyweight' and day_number = plan;
      perform public.save_workout(rid, (d + time '06:00') at time zone 'Asia/Manila',
        (d + time '06:50') at time zone 'Asia/Manila',
        (select jsonb_agg(jsonb_build_object('position', x.position, 'set_number', 1,
                 'routine_exercise_id', x.id, 'actual_value', 10))
         from public.routine_exercises x where x.routine_id = rid));
      msg := msg || 'R' || plan || ' ';
    end loop;
  exception when others then msg := msg || sqlerrm;
  end;
  select count(*) into n from public.workout_logs where user_id = ud and logged_date between mon and mon + 6;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Advanced 7 days: Monday to Sunday all saved (R1 R2 R3 R1 R2 R3 R1)',
    n = 7 and trim(msg) = 'R1 R2 R3 R1 R2 R3 R1', trim(msg) || '; ' || n || ' that week');

  -- ---------- clean up ----------
  delete from auth.users where id in (ua, ub, uc, ud);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.workout_logs where user_id in (ua, ub, uc, ud))
       + (select count(*) from public.workout_sets where user_id in (ua, ub, uc, ud))
       + (select count(*) from public.body_weights where user_id in (ua, ub, uc, ud)) into n;
  insert into test_results(test, pass, note) values ('Pretend users and their data cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
