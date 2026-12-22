-- Step 1.6 checks: workouts library (exercises, 12 routines) and pain rules.
-- Creates pretend users (and TEST exercises), checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/1_6_workouts.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua   uuid := gen_random_uuid();
  adm  uuid := gen_random_uuid();
  bw1  bigint;   -- beginner bodyweight routine
  ex1  bigint;   -- TEST exercise
  ex2  bigint;   -- TEST exercise (replacement)
  pike bigint;
  n    int;
  ok   boolean;
  msg  text;
  r    record;
begin
  select id into bw1 from public.routines where fitness_level = 'beginner' and equipment = 'bodyweight' and day_number = 1;
  select id into pike from public.exercises where name = 'Pike Push-up';

  -- ---------- library contents (from the PDF) ----------
  select count(*) into n from public.exercises;
  insert into test_results(test, pass, note) values ('1,338 exercises: 337 bodyweight, 297 dumbbell, 704 other',
    n = 1338 and (select count(*) from public.exercises where uses_dumbbell) = 297
      and (select count(*) from public.exercises where equipment = 'bodyweight') = 337,
    n || ' total, ' || (select count(*) from public.exercises where uses_dumbbell) || ' dumbbell');

  select count(*) into n from public.exercises where name ilike '%modified%'
    and id in (select exercise_id from public.routine_exercises);
  insert into test_results(test, pass, note) values ('No "(modified)" names in the routines (decided 2026-12-17)', n = 0, n || ' found');

  select count(distinct re.exercise_id) into n from public.routine_exercises re;
  insert into test_results(test, pass, note) values ('The routines still use the coach''s 54 exercises', n = 54, n || ' used');

  select string_agg(x.lvl || '/' || x.eq || ' ' || x.c, ', ' order by x.lvl, x.eq) into msg
  from (select fitness_level lvl, equipment eq, count(*) c from public.routines group by 1, 2) x;
  insert into test_results(test, pass, note) values ('12 routines: Beginner 1, Intermediate 2, Advanced 3 per equipment',
    msg = 'advanced/bodyweight 3, advanced/dumbbells 3, beginner/bodyweight 1, beginner/dumbbells 1, intermediate/bodyweight 2, intermediate/dumbbells 2', msg);

  select string_agg(c::text, ' ' order by lvl_order, eq, dn) into msg from (
    select case ro.fitness_level when 'beginner' then 1 when 'intermediate' then 2 else 3 end lvl_order,
           ro.equipment eq, ro.day_number dn, count(re.id) c
    from public.routines ro left join public.routine_exercises re on re.routine_id = ro.id
    group by 1, 2, 3) x;
  insert into test_results(test, pass, note) values ('Lines per routine match the PDF (134 total)',
    msg = '13 13 11 10 11 10 11 12 10 11 13 9', msg);

  select re.sets, re.target_min, re.target_max, re.unit, re.per_side into r
  from public.routine_exercises re join public.routines ro on ro.id = re.routine_id
  join public.exercises e on e.id = re.exercise_id
  where ro.fitness_level = 'advanced' and ro.equipment = 'bodyweight' and ro.day_number = 1 and e.name = 'Bulgarian Split Squat';
  insert into test_results(test, pass, note) values ('Advanced BW Day 1: Bulgarian Split Squat 4 sets, 12 each leg',
    r.sets = 4 and r.target_min = 12 and r.target_max = 12 and r.unit = 'reps' and r.per_side = 'leg',
    r.sets || ' x ' || r.target_min || '-' || r.target_max || ' ' || r.unit || ' each ' || r.per_side);

  select re.sets, re.target_min, re.target_max, re.unit into r
  from public.routine_exercises re join public.routines ro on ro.id = re.routine_id
  join public.exercises e on e.id = re.exercise_id
  where ro.fitness_level = 'beginner' and ro.equipment = 'bodyweight' and e.name = 'Kneeling Push-up (Male)';
  insert into test_results(test, pass, note) values ('Beginner BW: Kneeling Push-up 2 sets, 8-10 reps (a range)',
    r.sets = 2 and r.target_min = 8 and r.target_max = 10 and r.unit = 'reps',
    r.sets || ' x ' || r.target_min || '-' || r.target_max || ' ' || r.unit);

  select count(*) into n from public.routine_exercises re join public.exercises e on e.id = re.exercise_id
  where e.name in ('Plank', 'Superman Hold') and re.unit <> 'seconds';
  select string_agg(distinct re.target_min || '-' || re.target_max, ', ') into msg
  from public.routine_exercises re join public.exercises e on e.id = re.exercise_id where e.name = 'Plank';
  insert into test_results(test, pass, note) values ('Plank and Superman Hold are in seconds', n = 0, 'Plank: ' || msg);

  select re.target_min, re.per_side into r
  from public.routine_exercises re join public.routines ro on ro.id = re.routine_id
  join public.exercises e on e.id = re.exercise_id
  where ro.fitness_level = 'beginner' and ro.equipment = 'dumbbells' and e.name = 'Air Bike';
  insert into test_results(test, pass, note) values ('Beginner Dumbbell Air Bike (was Bicycle Crunch) is 12 each side (decided 2026-12-17)',
    r.target_min = 12 and r.per_side = 'side', r.target_min || ' each ' || coalesce(r.per_side, '(none)'));

  select re.muscle_group into msg
  from public.routine_exercises re join public.routines ro on ro.id = re.routine_id
  join public.exercises e on e.id = re.exercise_id
  where ro.fitness_level = 'advanced' and ro.equipment = 'dumbbells' and ro.day_number = 1 and e.name = 'Dumbbell Reverse Fly';
  insert into test_results(test, pass, note) values ('Muscle group kept as the coach wrote it (Adv DB Day 1 Reverse Fly = Shoulders)',
    msg = 'Shoulders', msg);

  select count(*) into n from public.routine_exercises re join public.routines ro on ro.id = re.routine_id
  join public.exercises e on e.id = re.exercise_id where ro.equipment = 'bodyweight' and e.uses_dumbbell;
  insert into test_results(test, pass, note) values ('No dumbbell exercise in a bodyweight routine', n = 0, n || ' found');

  select count(*) into n from public.pain_rules;
  insert into test_results(test, pass, note) values ('Safety filter: 2,983 rules (t5_pain_rules checks them)', n = 2983, n || ' rows');

  -- ---------- setup ----------
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  -- ---------- acting as TEST A ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  select (select count(*) from public.exercises) + (select count(*) from public.routines)
       + (select count(*) from public.routine_exercises) into n;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User can read exercises, routines and their lines', n = 1338 + 12 + 134, n || ' rows');
  execute 'set local role authenticated';

  begin
    insert into public.exercises (name) values ('TEST exercise by user');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot add an exercise', ok, msg);
  execute 'set local role authenticated';

  update public.routine_exercises set sets = 9 where routine_id = bw1;
  get diagnostics n = row_count;
  delete from public.routines where id = bw1;
  get diagnostics ok = row_count;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot change or delete a routine',
    n = 0 and not ok and (select count(*) from public.routine_exercises where routine_id = bw1 and sets = 2) = 13,
    'Beginner BW still has 13 lines of 2 sets');
  execute 'set local role authenticated';

  begin
    insert into public.pain_rules (exercise_id, pain_area, action) values (pike, 'chest', 'remove');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot add a pain rule', ok, msg);

  -- ---------- acting as TEST ADMIN ----------
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  begin
    insert into public.exercises (name, uses_dumbbell, dumbbell_count) values ('TEST Exercise A', true, 2) returning id into ex1;
    insert into public.exercises (name) values ('TEST Exercise B') returning id into ex2;
    update public.exercises set instruction_steps = array['TEST instructions'] where id = ex2;
    ok := true; msg := 'added 2, changed 1';
  exception when others then ok := false; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Admin can add and change exercises', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.routine_exercises (routine_id, position, exercise_id, muscle_group, sets, target_min, target_max, unit)
    values (bw1, 99, ex1, 'Abs', 2, 10, 10, 'reps');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A dumbbell exercise cannot be put in a bodyweight routine', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.routine_exercises (routine_id, position, exercise_id, muscle_group, sets, target_min, target_max, unit)
    values (bw1, 99, ex2, 'Abs', 2, 12, 10, 'reps');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A target range with max below min is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.routine_exercises (routine_id, position, exercise_id, muscle_group, sets, target_min, target_max, unit)
    values (bw1, 1, ex2, 'Abs', 2, 10, 10, 'reps');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Two exercises in the same spot of a routine is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.pain_rules (exercise_id, pain_area, action, replacement_exercise_id, target_min, target_max, unit)
      values (ex1, 'knee', 'replace', ex2, 12, 12, 'reps');
    insert into public.pain_rules (exercise_id, pain_area, action) values (ex1, 'waist', 'remove');
    ok := true; msg := 'saved replace + remove';
  exception when others then ok := false; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Admin can add pain rules (replace, remove)', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.pain_rules (exercise_id, pain_area, action) values (ex1, 'shoulder', 'replace');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('"Replace" without a replacement is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.pain_rules (exercise_id, pain_area, action, replacement_exercise_id) values (ex1, 'arms', 'remove', ex2);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('"Remove" with a replacement is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.pain_rules (exercise_id, pain_area, action) values (ex1, 'knee', 'allow');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Two rules for the same exercise and pain area is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    delete from public.exercises where id = pike;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An exercise still in a routine cannot be deleted', ok, msg);
  execute 'set local role authenticated';

  delete from public.exercises where id = ex1;
  execute 'reset role';
  select count(*) into n from public.pain_rules where exercise_id = ex1;
  insert into test_results(test, pass, note) values ('Deleting an exercise removes its pain rules', n = 0, n || ' left');

  -- ---------- not signed in ----------
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  begin
    select count(*) into n from public.routines;
    ok := (n = 0); msg := n || ' rows seen';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in cannot read workouts', ok, msg);

  -- ---------- clean up ----------
  delete from public.pain_rules where exercise_id in (select id from public.exercises where name like 'TEST%')
                                   or replacement_exercise_id in (select id from public.exercises where name like 'TEST%');
  delete from public.exercises where name like 'TEST%';
  delete from auth.users where id in (ua, adm);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.exercises where name like 'TEST%')
       + (select abs(count(*) - 2983) from public.pain_rules) into n;
  insert into test_results(test, pass, note) values ('Pretend users and TEST data cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
