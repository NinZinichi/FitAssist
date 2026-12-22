-- Step 2.6 checks: the schedule table (Allen, 2026-12-18) read as 7 steps in order where skipped
-- workout days wait and rest days pass by themselves (Allen, 2026-12-19); Day 1 again after a new
-- level or days per week and at sign-up; saving a workout with its sets (all or nothing); calories
-- (formula 7); the day a workout counts for (the day it was started); dumbbells; no skipped sets;
-- no deleting workouts.
-- Uses fixed past days (d0 = 30 days ago), so the result does not depend on today's weekday.
-- Creates pretend users, checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_6_workouts.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua    uuid := gen_random_uuid();   -- beginner, bodyweight, 3 days (R1 Rest R1 Rest R1 Rest Rest), 70 kg
  ub    uuid := gen_random_uuid();   -- intermediate, dumbbells 5 + 10 kg, 4 days (R1 R2 Rest R1 R2 Rest Rest), 60 kg
  uc    uuid := gen_random_uuid();   -- no fitness answers yet
  ud    uuid := gen_random_uuid();   -- advanced, bodyweight, 7 days (R1 R2 R3 R1 R2 R3 R1)
  today date := public.ph_today();
  d0    date;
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
  pd    int;
  pf    date;
  ok_text text;
begin
  d0 := today - 30;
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

  -- ================= THE SCHEDULE TABLE =================
  select count(*) into n from public.workout_schedule;
  select count(*) into plan from (
    select fitness_level, equipment, days_per_week from public.workout_schedule
    group by 1, 2, 3 having count(*) = 7 and count(routine_id) = days_per_week) x;
  insert into test_results(test, pass, note) values ('Schedule: 30 plans (15 per equipment, 3.5) x 7 steps, each with exactly "days per week" workout days',
    n = 210 and plan = 30, n || ' rows, ' || plan || ' plans right');

  select count(*) into n from public.workout_schedule s
  join public.routines r on r.id = s.routine_id
  where r.fitness_level <> s.fitness_level or r.equipment <> s.equipment;
  insert into test_results(test, pass, note) values ('Every planned routine has the level and equipment of its plan',
    n = 0, n || ' wrong');

  select string_agg(coalesce('R' || r.day_number, 'Rest'), ' ' order by s.weekday) into msg
  from public.workout_schedule s left join public.routines r on r.id = s.routine_id
  where s.fitness_level = 'intermediate' and s.equipment = 'dumbbells' and s.days_per_week = 3;
  insert into test_results(test, pass, note) values ('Intermediate 3 days = R1 Rest R2 Rest R1 Rest Rest (Allen''s table)',
    msg = 'R1 Rest R2 Rest R1 Rest Rest', msg);
  select count(*) into n from public.workout_schedule s join public.routines r on r.id = s.routine_id
  where s.weekday = 1 and r.day_number = 1;
  insert into test_results(test, pass, note) values ('Every plan starts with Day 1 = Routine 1', n = 30, n || ' of 30');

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
  insert into public.body_weights (user_id, weight_kg, recorded_on) values
    (ua, 70, today - 40), (ub, 60, today - 40), (uc, 80, today - 40), (ud, 75, today - 40);

  -- Sign-up answers (as each user): the program starts at Day 1 today.
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.profiles set sex = 'male', birthdate = (today - interval '25 years')::date, height_cm = 170,
    activity_factor = 1.55, goal = 'fat_loss', fitness_level = 'beginner', equipment = 'bodyweight', days_per_week = 3
  where id = ua;
  select program_day, program_day_from into pd, pf from public.profiles where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Sign-up answers: the program starts at Day 1, from today',
    pd = 1 and pf = today, 'Day ' || pd || ' from ' || pf);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    update public.profiles set program_day = 5 where id = ua;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  begin
    update public.workout_schedule set routine_id = null where fitness_level = 'beginner';
    get diagnostics n = row_count;
    ok := ok and n = 0; msg := msg || '; schedule rows changed: ' || n;
  exception when others then msg := msg || '; schedule: ' || sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Users cannot move their program day or change the schedule', ok, msg);

  update public.profiles set sex = 'female', birthdate = (today - interval '30 years')::date, height_cm = 160,
    activity_factor = 1.375, goal = 'general_fitness', fitness_level = 'intermediate', equipment = 'dumbbells',
    dumbbell_kind = 'fixed', dumbbell_weights_kg = '{5,10}', days_per_week = 4
  where id = ub;
  update public.profiles set sex = 'male', birthdate = (today - interval '28 years')::date, height_cm = 175,
    activity_factor = 1.725, goal = 'muscle_gain', fitness_level = 'advanced', equipment = 'bodyweight', days_per_week = 7
  where id = ud;
  -- Pretend their programs started 30 days ago (only the database can do this), to test past days.
  update public.profiles set program_day = 1, program_day_from = d0 where id in (ua, ub, ud);

  -- ================= TEST A: beginner 3 days = R1 Rest R1 Rest R1 Rest Rest =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into logv from public.save_workout(rb1,
    (d0 + time '10:00') at time zone 'Asia/Manila', (d0 + time '10:30') at time zone 'Asia/Manila', s_rb1);
  select count(*) into n from public.workout_sets where workout_log_id = logv.id;
  select program_day, program_day_from into pd, pf from public.profiles where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Day 1: the workout and every set are saved together',
    n = lines and logv.logged_date = d0 and logv.program_day = 1, n || ' of ' || lines || ' sets, Day ' || logv.program_day);
  insert into test_results(test, pass, note) values ('30 min bodyweight at 70 kg = 3.0 × 70 × 0.5 = 105 kcal (formula 7)',
    logv.met = 3.0 and logv.weight_kg = 70 and logv.hours_counted = 0.5 and logv.calories_burned = 105,
    logv.calories_burned || ' kcal');
  insert into test_results(test, pass, note) values ('After Day 1: Day 2 is a rest day, so Day 3 is from the day after',
    pd = 3 and pf = d0 + 2, 'Day ' || pd || ' from ' || (pf - d0) || ' days after Day 1');

  select string_agg(exercise_name, ',') into msg from public.workout_sets where workout_log_id = logv.id and position = 1;
  insert into test_results(test, pass, note) values ('Sets keep a copy of the exercise name', msg is not null, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (d0 + 1 + time '18:00') at time zone 'Asia/Manila',
      (d0 + 1 + time '18:40') at time zone 'Asia/Manila', s_rb1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'This is a rest day'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Rest day (Day 2): a workout is refused', ok, msg);

  -- Day 3 skipped on d0+2; it waits and is done on d0+4.
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    select * into logv from public.save_workout(rb1, (d0 + 4 + time '07:00') at time zone 'Asia/Manila',
      (d0 + 4 + time '07:30') at time zone 'Asia/Manila', s_rb1);
    ok := logv.program_day = 3; msg := 'Day ' || logv.program_day || ' on ' || logv.logged_date;
  exception when others then ok := false; msg := sqlerrm;
  end;
  select program_day, program_day_from into pd, pf from public.profiles where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Skipped Day 3 waits: done 2 days late, it is still Day 3', ok, msg);
  insert into test_results(test, pass, note) values ('Then Day 4 rests the next day; Day 5 is from the day after',
    pd = 5 and pf = d0 + 6, 'Day ' || pd || ' from d0+' || (pf - d0));
  insert into test_results(test, pass, note) values ('Program day 3 is saved as "Day 2" (rest days not counted; snapshot)',
    logv.workout_day = 2, 'Day ' || coalesce(logv.workout_day::text, '-'));

  -- Day 5 started 23:50 and finished 00:10: counts for the day it was started.
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    select * into logv from public.save_workout(rb1,
      (d0 + 6 + time '23:50') at time zone 'Asia/Manila', (d0 + 7 + time '00:10') at time zone 'Asia/Manila', s_rb1);
    ok := logv.logged_date = d0 + 6 and logv.program_day = 5; msg := 'Day ' || logv.program_day || ' on d0+' || (logv.logged_date - d0);
  exception when others then ok := false; msg := sqlerrm;
  end;
  select program_day, program_day_from into pd, pf from public.profiles where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('23:50 → 00:10 counts for the day it was started', ok, msg);
  insert into test_results(test, pass, note) values ('Two rest days (Day 6, Day 7) pass, then Day 1 again',
    pd = 1 and pf = d0 + 9, 'Day ' || pd || ' from d0+' || (pf - d0));

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (d0 + 6 + time '20:00') at time zone 'Asia/Manila',
      (d0 + 6 + time '20:20') at time zone 'Asia/Manila', s_rb1);
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A second workout the same day is refused (already finished today)',
    ok and msg = 'You already finished a workout today', msg);

  -- All or nothing: a set with 0 reps (no skipping) stops the whole save. (d0+9 is Day 1.)
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.workout_logs where user_id = ua;
  begin
    perform public.save_workout(rb1, (d0 + 9 + time '08:00') at time zone 'Asia/Manila',
      (d0 + 9 + time '08:30') at time zone 'Asia/Manila', jsonb_set(s_rb1, '{0,actual_value}', '0'));
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  select count(*) - n into n from public.workout_logs where user_id = ua;
  select program_day, program_day_from into pd, pf from public.profiles where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A 0-rep set is refused; nothing is half-saved and the day does not move',
    ok and n = 0 and pd = 1, msg || '; ' || n || ' new logs; Day ' || pd);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (d0 + 9 + time '08:00') at time zone 'Asia/Manila',
      (d0 + 9 + time '08:30') at time zone 'Asia/Manila', s_ri1);
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Sets from another routine are refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(rb1, (d0 + 9 + time '08:00') at time zone 'Asia/Manila',
      (d0 + 9 + time '08:30') at time zone 'Asia/Manila', '[]'::jsonb);
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A workout with no sets is refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri1, (d0 + 9 + time '08:00') at time zone 'Asia/Manila',
      (d0 + 9 + time '08:30') at time zone 'Asia/Manila', s_ri1);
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
  insert into test_results(test, pass, note) values ('Users cannot delete their workouts', ok and n = 3, msg || '; ' || n || ' kept');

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

  -- ================= TEST B: intermediate dumbbells 4 days = R1 R2 Rest R1 R2 Rest Rest =================
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into logv from public.save_workout(ri1, (d0 + time '07:00') at time zone 'Asia/Manila',
    (d0 + time '07:45') at time zone 'Asia/Manila', s_ri1);
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Day 1 Routine 1: 45 min dumbbells at 60 kg = 3.5 × 60 × 0.75 = 157.5 kcal',
    logv.met = 3.5 and logv.calories_burned = 157.5, logv.calories_burned || ' kcal');

  select count(*), min(dumbbell_kg) into n, msg from public.workout_sets
  where workout_log_id = logv.id and dumbbell_kg is not null;
  insert into test_results(test, pass, note) values ('Dumbbell weight saved on dumbbell sets', n > 0 and msg = '5.00',
    n || ' sets at ' || coalesce(msg, '-') || ' kg');

  -- Dumbbell count (1 or 2, Allen 2026-12-19) copied onto each dumbbell set; none on bodyweight sets.
  select count(*) filter (where s.dumbbell_kg is not null and s.dumbbell_count = e.dumbbell_count),
         count(*) filter (where s.dumbbell_kg is not null),
         count(*) filter (where s.dumbbell_kg is null and s.dumbbell_count is not null)
    into n, plan, pd
  from public.workout_sets s join public.exercises e on e.id = s.exercise_id where s.workout_log_id = logv.id;
  insert into test_results(test, pass, note) values ('Each dumbbell set keeps how many dumbbells (copied that day)',
    n = plan and n > 0 and pd = 0, n || ' of ' || plan || ' dumbbell sets; ' || pd || ' bodyweight sets with a count');

  select count(*) filter (where dumbbell_count = 1), count(*) filter (where dumbbell_count = 2),
         count(*) filter (where uses_dumbbell <> (dumbbell_count is not null))
    into n, plan, pd from public.exercises
    where id in (select exercise_id from public.routine_exercises);
  insert into test_results(test, pass, note) values ('The coach''s exercises: 8 use 1 dumbbell, 13 use 2, bodyweight none',
    n = 8 and plan = 13 and pd = 0, n || ' / ' || plan || ' / ' || pd || ' wrong');

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri1, (d0 + 1 + time '07:00') at time zone 'Asia/Manila',
      (d0 + 1 + time '07:45') at time zone 'Asia/Manila', s_ri1);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'This is not the routine for this day'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Day 2 is Routine 2: Routine 1 is refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri2, (d0 + 1 + time '07:00') at time zone 'Asia/Manila',
      (d0 + 1 + time '07:45') at time zone 'Asia/Manila',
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
    perform public.save_workout(ri2, (d0 + 1 + time '07:00') at time zone 'Asia/Manila',
      (d0 + 1 + time '07:45') at time zone 'Asia/Manila',
      (select jsonb_agg(s - 'dumbbell_kg') from jsonb_array_elements(s_ri2) s));
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'Pick one of your own dumbbells'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A dumbbell set without a weight is refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri2, (d0 + 1 + time '07:00') at time zone 'Asia/Manila',
      (d0 + 1 + time '07:45') at time zone 'Asia/Manila', s_ri2);
    msg := 'saved';
  exception when others then msg := sqlerrm;
  end;
  -- Changing equipment keeps the place (Day 3 rest, so Day 4 from d0+3).
  update public.profiles set equipment = 'bodyweight', dumbbell_kind = null, dumbbell_weights_kg = '{}' where id = ub;
  select program_day, program_day_from into pd, pf from public.profiles where id = ub;
  update public.profiles set equipment = 'dumbbells', dumbbell_kind = 'fixed', dumbbell_weights_kg = '{5,10}' where id = ub;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Day 2 Routine 2 with own dumbbells is saved', msg = 'saved', msg);
  insert into test_results(test, pass, note) values ('Changing equipment keeps the place (Day 4)',
    pd = 4 and pf = d0 + 3, 'Day ' || pd || ' from d0+' || (pf - d0));

  -- New days per week: Day 1 again, from today; a workout on an older day is refused.
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.profiles set days_per_week = 6 where id = ub;
  select program_day, program_day_from into pd, pf from public.profiles where id = ub;
  begin
    perform public.save_workout(ri1, (d0 + 3 + time '07:00') at time zone 'Asia/Manila',
      (d0 + 3 + time '07:45') at time zone 'Asia/Manila', s_ri1);
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('New days per week: back to Day 1, from today',
    pd = 1 and pf = today, 'Day ' || pd || ' from ' || pf);
  insert into test_results(test, pass, note) values ('A workout on a day before the new program started is refused', ok, msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.profiles set fitness_level = 'beginner' where id = ub;
  select program_day, program_day_from into pd, pf from public.profiles where id = ub;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('New fitness level: Day 1, from today',
    pd = 1 and pf = today, 'Day ' || pd || ' from ' || pf);

  -- ================= TEST D: advanced 7 days = R1 R2 R3 R1 R2 R3 R1; a skipped day waits =================
  perform set_config('request.jwt.claims', json_build_object('sub', ud, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  msg := '';
  begin
    for i in 0..7 loop
      -- skip d0+2: that day's routine (Day 3) waits until d0+3
      continue when i = 2;
      d := d0 + i;
      select s.routine_id, r.day_number into rid, plan from public.workout_schedule s join public.profiles p
        on p.id = ud and s.fitness_level = p.fitness_level and s.equipment = p.equipment
        and s.days_per_week = p.days_per_week and s.weekday = p.program_day
      join public.routines r on r.id = s.routine_id;
      perform public.save_workout(rid, (d + time '06:00') at time zone 'Asia/Manila',
        (d + time '06:50') at time zone 'Asia/Manila',
        (select jsonb_agg(jsonb_build_object('position', x.position, 'set_number', 1,
                 'routine_exercise_id', x.id, 'actual_value', 10))
         from public.routine_exercises x where x.routine_id = rid));
      msg := msg || 'R' || plan || ' ';
    end loop;
  exception when others then msg := msg || sqlerrm;
  end;
  select string_agg('D' || program_day, ' ' order by logged_date) into ok_text from public.workout_logs where user_id = ud;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('7 days, one day skipped: R1 R2 (skip) R3 R1 R2 R3 R1, no day lost',
    trim(msg) = 'R1 R2 R3 R1 R2 R3 R1', trim(msg) || '; ' || ok_text);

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
