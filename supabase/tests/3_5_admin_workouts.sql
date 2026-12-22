-- Step 3.5 checks: Web Admin Workouts page (exercises, routines, days), the safety filter, and that an admin's
-- edit or delete during a workout never spoils it. Old workouts never change.
-- Creates pretend users, TEST exercises and TEST routines, then deletes them. The days that a TEST routine takes
-- are given back to the routines that had them. No real person's data is read.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/3_5_admin_workouts.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
grant insert on test_results to authenticated;
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua uuid := gen_random_uuid();  adm uuid := gen_random_uuid();
  today date := public.ph_today();
  lib_before text; lib_after text;
  e1 bigint; e2 bigint; e3 bigint; e4 bigint; ed bigint; r1 bigint; r2 bigint; coach1 bigint; bwx bigint; line1 bigint;
  was timestamptz; ls jsonb; prog jsonb; started jsonb; sets jsonb; logv public.workout_logs; other public.workout_logs;
  n int; m int; ok boolean; msg text; r record; what text; before_sets text;
  lib_sql text := $q$ select md5(
      (select string_agg(json_build_array(id, name, uses_dumbbell, dumbbell_count, starting_one)::text, '|' order by id) from public.exercises)
   || (select string_agg(json_build_array(id, fitness_level, equipment, day_number, title, rest_seconds, starting_one)::text, '|' order by id) from public.routines)
   || (select string_agg(json_build_array(id, routine_id, position, exercise_id, muscle_group, sets, target_min, target_max, unit, per_side)::text, '|' order by id) from public.routine_exercises)
   || (select string_agg(json_build_array(fitness_level, equipment, days_per_week, weekday, routine_id)::text, '|' order by fitness_level, equipment, days_per_week, weekday) from public.workout_schedule)
   || (select count(*) from public.pain_rules)) $q$;
begin
  execute lib_sql into lib_before;
  select id into coach1 from public.routines where fitness_level = 'beginner' and equipment = 'bodyweight' and day_number = 1;
  select x.exercise_id into bwx from public.routine_exercises x where x.routine_id = coach1 order by position limit 1;

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;
  insert into public.body_weights (user_id, weight_kg, recorded_on) values (ua, 70, today - 5);
  update public.profiles set sex = 'male', birthdate = (today - interval '25 years')::date, height_cm = 170, activity_factor = 1.55,
    goal = 'fat_loss', fitness_level = 'beginner', equipment = 'bodyweight', days_per_week = 3, onboarding_completed = true where id = ua;

  -- ================= A NORMAL USER =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  n := 0;
  begin perform public.admin_list_exercises(); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_exercise_details(1); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_save_exercise(null, null, 'TEST x', null, '[]'); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_delete_exercise(1); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_list_routines(); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_save_routine(null, null, 'TEST x', 'beginner', 'bodyweight', 30::smallint, '[]', '[]'); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_delete_routine(1); exception when insufficient_privilege then n := n + 1; end;
  insert into test_results(test, pass, note) values ('A normal user cannot use any of the seven admin functions', n = 7, n || ' of 7 refused');
  update public.workout_schedule set routine_id = null;
  get diagnostics n = row_count;
  begin insert into public.workout_starts select ua, 1, 'beginner', 'bodyweight', 3, 1, null, 1, 1, '[]', now(); ok := false;
  exception when insufficient_privilege then ok := true; end;
  insert into test_results(test, pass, note) values ('A user cannot change the days or write a workout start', n = 0 and ok, n || ' days changed');
  prog := public.my_program();
  insert into test_results(test, pass, note) values ('The phone gets the program: 7 days, Routine 1, 13 exercises, 30 s rest',
    jsonb_array_length(prog -> 'schedule') = 7 and jsonb_array_length(prog -> 'routines') = 1
    and jsonb_array_length(prog #> '{routines,0,lines}') = 13 and prog #>> '{routines,0,rest_seconds}' = '30',
    jsonb_array_length(prog #> '{routines,0,lines}') || ' lines');

  -- ================= EXERCISES =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  select count(*), max(total) into n, m from public.admin_list_exercises(p_limit => 100);
  insert into test_results(test, pass, note) values ('Exercise list: 1,338, all "Added by admin"', n = 100 and m = 1338
    and not exists (select 1 from public.admin_list_exercises(p_limit => 100) x where x.added_by_name <> 'admin'), n || ' / ' || m);
  select max(total) into n from public.admin_list_exercises(p_equipment => 'bodyweight');
  select max(total) into m from public.admin_list_exercises(p_equipment => '1');
  select count(*) into r from public.admin_list_exercises('squat goblet', p_equipment => '1', p_muscle => 'Legs', p_used => true, p_safety => true);
  insert into test_results(test, pass, note) values ('Exercise filters: 337 bodyweight, 105 with 1 dumbbell; search + 4 filters together',
    n = 337 and m = 105 and r.count = 1, n || ' / ' || m || ' / ' || r.count);

  e1 := public.admin_save_exercise(null, null, ' TEST Jump ', null, '[]');
  e2 := public.admin_save_exercise(null, null, 'TEST Bridge', null, '[]');
  e3 := public.admin_save_exercise(null, null, 'TEST Row', null, '[]');
  e4 := public.admin_save_exercise(null, null, 'TEST Extra', null, '[]');
  ed := public.admin_save_exercise(null, null, 'TEST Dumbbell', 2::smallint, '[]');
  select * into r from public.admin_list_exercises(p_id => e1);
  insert into test_results(test, pass, note) values ('Added exercise: name trimmed, bodyweight, added by the admin''s name',
    r.name = 'TEST Jump' and r.dumbbell_count is null and r.added_by_name = 'TEST ADMIN' and r.rule_count = 0, r.name || ', ' || r.added_by_name);
  begin perform public.admin_save_exercise(null, null, 'test JUMP', null, '[]'); ok := false; exception when unique_violation then ok := true; end;
  insert into test_results(test, pass, note) values ('The same name in other capital letters is refused', ok, null);
  begin perform public.admin_save_exercise(e1, r.updated_at - interval '1 second', 'TEST overwrite', null, '[]'); ok := false;
  exception when others then get stacked diagnostics msg = pg_exception_hint; ok := msg = 'changed'; end;
  insert into test_results(test, pass, note) values ('Another admin''s change is not overwritten (exercise)', ok, msg);

  -- the safety filter
  perform public.admin_save_exercise(e1, r.updated_at, 'TEST Jump', null, jsonb_build_array(
    jsonb_build_object('pain_area', 'knee', 'action', 'replace', 'replacement_exercise_id', e2, 'target_min', 12, 'target_max', 12, 'unit', 'reps'),
    jsonb_build_object('pain_area', 'waist', 'action', 'remove'),
    jsonb_build_object('pain_area', 'shoulder', 'action', 'allow')));
  ls := public.admin_exercise_details(e1);
  insert into test_results(test, pass, note) values ('Safety filter saved with the exercise: replace, remove, allow',
    jsonb_array_length(ls -> 'rules') = 3 and ls::text like '%TEST Bridge%', jsonb_array_length(ls -> 'rules') || ' rules');
  n := 0; msg := '';
  foreach ls in array array[
    jsonb_build_object('pain_area', 'knee', 'action', 'replace'),
    jsonb_build_object('pain_area', 'knee', 'action', 'replace', 'replacement_exercise_id', e2),
    jsonb_build_object('pain_area', 'knee', 'action', 'replace', 'replacement_exercise_id', e2, 'target_min', 10, 'target_max', 400, 'unit', 'reps'),
    jsonb_build_object('pain_area', 'knee', 'action', 'replace', 'replacement_exercise_id', e2, 'target_min', 10, 'target_max', 700, 'unit', 'seconds'),
    jsonb_build_object('pain_area', 'knee', 'action', 'replace', 'replacement_exercise_id', ed, 'target_min', 10, 'target_max', 10, 'unit', 'reps'),
    jsonb_build_object('pain_area', 'knee', 'action', 'replace', 'replacement_exercise_id', e3, 'target_min', 10, 'target_max', 10, 'unit', 'reps'),
    jsonb_build_object('pain_area', 'nose', 'action', 'remove')] loop
    begin perform public.admin_save_exercise(e3, (select updated_at from public.exercises where id = e3), 'TEST Row', null, jsonb_build_array(ls));
      msg := msg || ls::text;
    exception when others then n := n + 1; end;
  end loop;
  insert into test_results(test, pass, note) values ('Wrong rules refused: no replacement, no target, too high, dumbbell for bodyweight, itself, unknown area',
    n = 7, n || ' of 7 ' || msg);
  begin perform public.admin_save_exercise(e2, (select updated_at from public.exercises where id = e2), 'TEST Bridge', 1::smallint, '[]'); ok := false;
  exception when others then get stacked diagnostics msg = pg_exception_hint; ok := msg = 'rule_dumbbell'; end;
  insert into test_results(test, pass, note) values ('A replacement for a bodyweight exercise cannot become a dumbbell exercise', ok, msg);
  begin perform public.admin_delete_exercise(e2); ok := false;
  exception when others then get stacked diagnostics msg = pg_exception_hint; ok := msg = 'in_use'; end;
  insert into test_results(test, pass, note) values ('An exercise used as a replacement cannot be deleted', ok, msg);
  begin perform public.admin_save_exercise(bwx, (select updated_at from public.exercises where id = bwx),
      (select name from public.exercises where id = bwx), 2::smallint, '[]'); ok := false;
  exception when others then get stacked diagnostics msg = pg_exception_hint; ok := msg = 'in_bodyweight'; end;
  insert into test_results(test, pass, note) values ('An exercise in a bodyweight routine cannot become a dumbbell exercise', ok, msg);

  -- ================= ROUTINES =================
  select count(*), max(total) into n, m from public.admin_list_routines(p_limit => 50);
  select max(total) into r from public.admin_list_routines('goblet', 'beginner', 'dumbbells', true);
  insert into test_results(test, pass, note) values ('Routine list: 12, all shown to users; search by an exercise in it',
    n = 12 and r.max = 1 and not exists (select 1 from public.admin_list_routines(p_shown => false)), n || ' / ' || r.max);
  ls := jsonb_build_array(
    jsonb_build_object('exercise_id', e1, 'muscle_group', 'Legs', 'sets', 2, 'target_min', 8, 'target_max', 10, 'unit', 'reps', 'per_side', 'leg'),
    jsonb_build_object('exercise_id', e3, 'muscle_group', 'Back', 'sets', 3, 'target_min', 30, 'target_max', 45, 'unit', 'seconds'));
  r1 := public.admin_save_routine(null, null, ' TEST Upper ', 'beginner', 'bodyweight', 60::smallint, ls, '[]');
  select * into r from public.admin_list_routines(p_id => r1);
  insert into test_results(test, pass, note) values ('A routine without days is saved but not shown to users',
    r.title = 'TEST Upper' and not r.shown and r.exercise_count = 2 and r.set_count = 5 and r.rest_seconds = 60 and r.added_by_name = 'TEST ADMIN'
    and r.day_number = 2, r.title || ', number ' || r.day_number);
  n := 0; msg := '';
  for what in select unnest(array['no name', 'no lines', 'twice', 'dumbbell', '11 sets', '301 reps', '601 s', 'max below min', 'side on a hold', 'rest 5 s', '31 lines']) loop
    begin
      perform public.admin_save_routine(null, null, case what when 'no name' then ' ' else 'TEST bad' end, 'beginner', 'bodyweight',
        case what when 'rest 5 s' then 5 else 30 end::smallint,
        case what
          when 'no lines' then '[]'
          when 'twice' then jsonb_build_array(ls -> 0, ls -> 0)
          when 'dumbbell' then jsonb_build_array((ls -> 0) || jsonb_build_object('exercise_id', ed))
          when '11 sets' then jsonb_build_array((ls -> 0) || '{"sets":11}')
          when '301 reps' then jsonb_build_array((ls -> 0) || '{"target_max":301}')
          when '601 s' then jsonb_build_array((ls -> 1) || '{"target_max":601}')
          when 'max below min' then jsonb_build_array((ls -> 0) || '{"target_max":7}')
          when 'side on a hold' then jsonb_build_array((ls -> 1) || '{"per_side":"leg"}')
          when '31 lines' then (select jsonb_agg((ls -> 0) || jsonb_build_object('exercise_id', x.id)) from (select id from public.exercises where not uses_dumbbell limit 31) x)
          else ls end, '[]');
      msg := msg || what || '; ';
    exception when others then n := n + 1; end;
  end loop;
  insert into test_results(test, pass, note) values ('Wrong routines refused (name, lines, limits, dumbbell in bodyweight, rest)', n = 11, n || ' of 11 ' || msg);
  begin perform public.admin_save_routine(r1, r.updated_at - interval '1 second', 'TEST x', 'beginner', 'bodyweight', 60::smallint, ls, '[]'); ok := false;
  exception when others then get stacked diagnostics msg = pg_exception_hint; ok := msg = 'changed'; end;
  insert into test_results(test, pass, note) values ('Another admin''s change is not overwritten (routine)', ok, msg);

  -- days
  n := 0;
  begin   -- one workout day too many
    perform public.admin_save_routine(r1, r.updated_at, 'TEST Upper', 'beginner', 'bodyweight', 60::smallint, ls, '[{"days_per_week":3,"day":2,"was":null}]');
  exception when others then get stacked diagnostics msg = pg_exception_hint; n := n + (msg = 'days')::int; end;
  begin   -- the days were seen differently
    perform public.admin_save_routine(r1, r.updated_at, 'TEST Upper', 'beginner', 'bodyweight', 60::smallint, ls, '[{"days_per_week":3,"day":1,"was":null}]');
  exception when others then get stacked diagnostics msg = pg_exception_hint; n := n + (msg = 'days_changed')::int; end;
  begin perform public.admin_delete_routine(coach1);
  exception when others then get stacked diagnostics msg = pg_exception_hint; n := n + (msg = 'has_days')::int; end;
  begin   -- a routine that users have keeps its level
    perform public.admin_save_routine(coach1, (select updated_at from public.routines where id = coach1), null, 'advanced', 'bodyweight', 30::smallint, ls, '[]');
  exception when others then get stacked diagnostics msg = pg_exception_hint; n := n + (msg = 'has_days')::int; end;
  begin delete from public.workout_schedule where fitness_level = 'beginner' and days_per_week = 3 and weekday = 1;
  exception when others then get stacked diagnostics msg = pg_exception_hint; n := n + (msg = 'days')::int; end;
  insert into test_results(test, pass, note) values ('A 3-day plan always keeps 3 workout days; a routine with days cannot be deleted or moved to another level', n = 5, n || ' of 5 refused');

  select updated_at into was from public.routines where id = coach1;
  perform public.admin_save_routine(r1, r.updated_at, 'TEST Upper', 'beginner', 'bodyweight', 60::smallint, ls,
    jsonb_build_array(jsonb_build_object('days_per_week', 3, 'day', 1, 'was', coach1)));
  select * into r from public.admin_list_routines(p_id => r1);
  insert into test_results(test, pass, note) values ('Day 1 of the 3-day plan goes from Routine 1 to the TEST routine',
    r.shown and (select count(*) from public.workout_schedule where routine_id = r1) = 1
    and (select count(*) from public.workout_schedule where routine_id = coach1) = 24, null);

  -- ================= THE USER'S WORKOUT =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  prog := public.my_program();
  insert into test_results(test, pass, note) values ('The user now has the TEST routine on Day 1, with 60 s rest',
    prog #>> '{schedule,0,day_number}' = '2' and jsonb_array_length(prog -> 'routines') = 2 and prog #>> '{routines,1,rest_seconds}' = '60'
    and prog #>> '{routines,1,lines,0,name}' = 'TEST Jump', prog #>> '{routines,1,title}');

  insert into public.user_pain_areas (user_id, pain_area) values (ua, 'shoulder');
  prog := public.my_program();
  ok := prog #>> '{routines,1,lines,0,name}' = 'TEST Jump';
  insert into public.user_pain_areas (user_id, pain_area) values (ua, 'knee');
  prog := public.my_program();
  insert into test_results(test, pass, note) values ('Safety filter: Allow keeps it; Replace gives the other exercise, its own reps, the same sets, and says why',
    ok and prog #>> '{routines,1,lines,0,name}' = 'TEST Bridge' and prog #>> '{routines,1,lines,0,target_max}' = '12'
    and prog #>> '{routines,1,lines,0,sets}' = '2' and prog #>> '{routines,1,lines,0,per_side}' is null
    and prog #>> '{routines,1,lines,0,replaces}' = 'TEST Jump' and prog #> '{routines,1,lines,0,pain_areas}' = '["Knee"]',
    prog #>> '{routines,1,lines,0,name}');
  insert into public.user_pain_areas (user_id, pain_area) values (ua, 'waist');
  prog := public.my_program();
  insert into test_results(test, pass, note) values ('Two pain areas: the strictest (Remove) wins, and it is listed as left out',
    jsonb_array_length(prog #> '{routines,1,lines}') = 1 and prog #>> '{routines,1,left_out,0,name}' = 'TEST Jump'
    and prog #> '{routines,1,left_out,0,pain_areas}' = '["Waist"]', prog #>> '{routines,1,left_out}');
  delete from public.user_pain_areas where user_id = ua and pain_area = 'waist';

  -- the replacement is itself not safe
  execute 'reset role';
  insert into public.pain_rules (exercise_id, pain_area, action) values (e2, 'shoulder', 'remove');
  execute 'set local role authenticated';
  prog := public.my_program();
  ok := jsonb_array_length(prog #> '{routines,1,lines}') = 1 and prog #>> '{routines,1,left_out,0,name}' = 'TEST Jump';
  execute 'reset role';
  delete from public.pain_rules where exercise_id = e2;
  -- the replacement is already in the routine
  update public.pain_rules set replacement_exercise_id = e3 where exercise_id = e1 and pain_area = 'knee';
  execute 'set local role authenticated';
  prog := public.my_program();
  insert into test_results(test, pass, note) values ('A replacement that is not safe either, or already in the routine: the exercise is left out',
    ok and jsonb_array_length(prog #> '{routines,1,lines}') = 1 and prog #>> '{routines,1,lines,0,name}' = 'TEST Row', null);
  execute 'reset role';
  update public.pain_rules set replacement_exercise_id = e2 where exercise_id = e1 and pain_area = 'knee';
  execute 'set local role authenticated';

  -- ================= AN EDIT DURING THE WORKOUT =================
  started := public.start_workout(r1);
  select jsonb_agg(jsonb_build_object('position', l.n, 'set_number', s, 'routine_exercise_id', (l.x ->> 'id')::bigint, 'actual_value', 11))
    into sets from jsonb_array_elements(started) with ordinality l(x, n), generate_series(1, (l.x ->> 'sets')::int) s;
  insert into test_results(test, pass, note) values ('Start gives the lines the user sees (after the safety filter)',
    started = prog #> '{routines,1,lines}' or (jsonb_array_length(started) = 2 and started #>> '{0,name}' = 'TEST Bridge'), jsonb_array_length(started) || ' lines');

  -- the admin now removes one exercise, lowers the sets of the other, changes its target, renames it, takes the day away,
  -- deletes the whole routine and the exercise
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  perform public.admin_save_routine(r1, (select updated_at from public.routines where id = r1), 'TEST New name', 'beginner', 'bodyweight', 90::smallint,
    jsonb_build_array((ls -> 1) || jsonb_build_object('sets', 1, 'target_max', 50), (ls -> 0) || jsonb_build_object('exercise_id', e4)),
    jsonb_build_array(jsonb_build_object('days_per_week', 3, 'day', 1, 'was', r1)));
  select title into msg from public.routines where id = coach1;
  perform public.admin_save_routine(coach1, (select updated_at from public.routines where id = coach1), msg, 'beginner', 'bodyweight', 30::smallint,
    (select jsonb_agg(to_jsonb(x) order by position) from public.routine_exercises x where routine_id = coach1),
    (select jsonb_agg(jsonb_build_object('days_per_week', days_per_week, 'day', weekday, 'was', routine_id)) from public.workout_schedule
      where fitness_level = 'beginner' and equipment = 'bodyweight' and routine_id is not null));
  perform public.admin_delete_routine(r1);
  perform public.admin_save_exercise(e1, (select updated_at from public.exercises where id = e1), 'TEST Jump', null, '[]');
  perform public.admin_delete_exercise(e2);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  perform public.my_program();   -- the phone reloads in between
  begin
    logv := public.save_workout(r1, now() - interval '30 minutes', now(), sets);
    msg := 'saved';
  exception when others then msg := sqlerrm; end;
  select string_agg(distinct exercise_name || ' ' || target_max || ' ' || unit, ', ' order by exercise_name || ' ' || target_max || ' ' || unit), count(*)
    into what, n from public.workout_sets where workout_log_id = logv.id;
  insert into test_results(test, pass, note) values ('Routine edited, its day taken away and the routine and exercise deleted during the workout: it saves, as the user did it',
    msg = 'saved' and n = 5 and what = 'TEST Bridge 12 reps, TEST Row 45 seconds' and logv.routine_title = 'TEST Upper' and logv.routine_id is null
    and logv.workout_day = 1 and logv.calories_burned = 105, msg || ': ' || coalesce(what, '-') || ', ' || n || ' sets');
  select program_day, program_day_from into r from public.profiles where id = ua;
  insert into test_results(test, pass, note) values ('After it the program goes on to Day 3', r.program_day = 3 and r.program_day_from = today + 2
    and not exists (select 1 from public.workout_starts where user_id = ua), 'Day ' || r.program_day);

  -- ================= OLD WORKOUTS NEVER CHANGE =================
  select md5(string_agg(to_jsonb(s)::text, '|' order by id)) || to_jsonb(logv)::text into before_sets from public.workout_sets s where workout_log_id = logv.id;
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  select count(*) into n from public.workout_logs where user_id = ua;
  select n + count(*) into n from public.workout_sets where user_id = ua;
  select n + count(*) into n from public.workout_starts where user_id = ua;
  insert into test_results(test, pass, note) values ('The admin still cannot see workouts, sets or a started workout', n = 0, n || ' rows');
  perform public.admin_save_exercise(e3, (select updated_at from public.exercises where id = e3), 'TEST Renamed', null, '[]');
  execute 'reset role';
  select * into other from public.workout_logs where id = logv.id;
  insert into test_results(test, pass, note) values ('An old workout stays the same after its exercise is renamed',
    before_sets = (select md5(string_agg(to_jsonb(s)::text, '|' order by id)) || to_jsonb(other)::text from public.workout_sets s where workout_log_id = logv.id), null);

  -- ================= REST DAYS THAT APPEAR =================
  -- (the finished workout is removed first: only one a day)
  delete from public.workout_logs where user_id = ua;
  update public.profiles set program_day = 2, program_day_from = today where id = ua;   -- Day 2 is a rest day in the 3-day plan
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  prog := public.my_program();
  insert into test_results(test, pass, note) values ('The user''s day became a rest day: it passes, Day 3 is tomorrow',
    prog ->> 'program_day' = '3' and (prog ->> 'program_day_from')::date = today + 1, 'Day ' || (prog ->> 'program_day'));
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.admin_save_exercise(e3, (select updated_at from public.exercises where id = e3), 'TEST Row', null, '[{"pain_area":"knee","action":"remove"}]');
  r2 := public.admin_save_routine(null, null, 'TEST Only row', 'beginner', 'bodyweight', 30::smallint, jsonb_build_array(ls -> 1),
    jsonb_build_array(jsonb_build_object('days_per_week', 3, 'day', 1, 'was', coach1)));
  execute 'reset role';
  update public.profiles set program_day = 1, program_day_from = today where id = ua;
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  prog := public.my_program();
  insert into test_results(test, pass, note) values ('Everything left out by the safety filter: that day is a rest day and the user is not stuck',
    prog #> '{schedule,0,day_number}' = 'null' and prog ->> 'program_day' = '3', 'Day ' || (prog ->> 'program_day'));
  begin perform public.start_workout(r2); ok := false; exception when others then ok := sqlerrm = 'This is a rest day'; msg := sqlerrm; end;
  insert into test_results(test, pass, note) values ('It cannot be started then', ok, msg);
  execute 'reset role';

  -- a new level ends a workout that was started before it
  update public.profiles set program_day = 3, program_day_from = today where id = ua;
  execute 'set local role authenticated';
  started := public.start_workout(coach1);
  update public.profiles set fitness_level = 'intermediate' where id = ua;
  begin perform public.save_workout(coach1, now() - interval '30 minutes', now(),
      jsonb_build_array(jsonb_build_object('position', 1, 'set_number', 1, 'routine_exercise_id', started #> '{0,id}', 'actual_value', 5)));
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'This routine is not in your program'; msg := sqlerrm; end;
  insert into test_results(test, pass, note) values ('The user''s own new level during a workout still refuses the save, as before', ok, msg);
  execute 'reset role';

  -- ================= A LINE KEEPS ITS LINK; ADMIN DELETED =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select id into line1 from public.routine_exercises where routine_id = r2 and exercise_id = e3;
  perform public.admin_save_routine(r2, (select updated_at from public.routines where id = r2), 'TEST Only row', 'beginner', 'bodyweight', 30::smallint,
    jsonb_build_array((ls -> 0) || jsonb_build_object('exercise_id', e4), ls -> 1),
    jsonb_build_array(jsonb_build_object('days_per_week', 3, 'day', 1, 'was', r2)));
  insert into test_results(test, pass, note) values ('Moving a line down keeps the line itself',
    (select position from public.routine_exercises where id = line1) = 2, null);
  execute 'reset role';
  delete from auth.users where id = adm;
  insert into test_results(test, pass, note) values ('When the admin''s account is deleted, the exercise and routine stay',
    exists (select 1 from public.routines where id = r2 and added_by is null) and exists (select 1 from public.exercises where id = e3 and added_by is null), null);

  -- ---------- clean up ----------
  update public.workout_schedule set routine_id = coach1 where routine_id = r2;
  delete from public.routines where title like 'TEST%';
  delete from public.exercises where name like 'TEST%' and id = e1;
  delete from public.exercises where name like 'TEST%';
  delete from auth.users where id = ua;
  execute lib_sql into lib_after;
  select (select count(*) from auth.users where email like 'test-%@fitassist.test') + (select count(*) from public.exercises where name like 'TEST%')
       + (select count(*) from public.routines where title like 'TEST%') into n;
  insert into test_results(test, pass, note) values ('Cleaned up; exercises, routines, lines and days are exactly as before', n = 0 and lib_before = lib_after, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
