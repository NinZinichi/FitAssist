-- Tweak 1 checks: the exercise dataset (1,324 exercises) in the exercises table, its pictures, and the Web Admin's
-- equipment, muscles and how-to steps.
-- Creates pretend users and TEST exercises, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/t1_exercise_dataset.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
grant insert on test_results to authenticated;
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua uuid := gen_random_uuid();  adm uuid := gen_random_uuid();
  n int; m int; k int; ok boolean; msg text; r record; d jsonb; e1 bigint;
  missing text[] := array['Reverse Lunge', 'Superman Hold', 'Reverse Snow Angels', 'Pike Push-up', 'Elevated Pike Push-up',
    'Self-Resisted Biceps Curl', 'Hamstring Walkout', 'Prone W Raises', 'Prone Y Raises', 'Prone Swimmers', 'Plank',
    'Bulgarian Split Squat', 'Dumbbell Floor Press', 'Dumbbell Squeeze Press'];
begin
  -- ---------- what is in the table ----------
  select count(*), count(dataset_id) into n, m from public.exercises;
  insert into test_results(test, pass, note) values ('1,338 exercises, 1,324 of them from the dataset', n = 1338 and m = 1324, n || ' / ' || m);
  select count(*) into n from public.exercises where dataset_id is not null
    and num_nulls(equipment, body_part, target_muscle, image_path, gif_path) = 0 and cardinality(secondary_muscles) > 0;
  insert into test_results(test, pass, note) values ('Every dataset exercise has equipment, body part, muscles, picture and GIF', n = 1324, n::text);
  select count(*) into n from public.exercises where dataset_id is not null and cardinality(instruction_steps) > 0;
  select string_agg(dataset_id, ' ' order by dataset_id) into msg from public.exercises
    where dataset_id is not null and cardinality(instruction_steps) = 0;
  insert into test_results(test, pass, note) values ('1,318 have steps; the 6 whose steps did not match are empty',
    n = 1318 and msg = '0430 0656 0697 1766 1771 3211', msg);
  select count(*) into n from public.exercises where instructions is distinct from nullif(array_to_string(instruction_steps, ' '), '');
  insert into test_results(test, pass, note) values ('The full text always equals the steps', n = 0, n || ' different');
  select count(*) into n from public.exercises where name = any (missing) and dataset_id is null
    and num_nonnulls(body_part, target_muscle, instructions, image_path, gif_path) = 0;
  insert into test_results(test, pass, note) values ('The coach''s 14 that are not in the dataset stayed, without details', n = 14, n::text);
  -- letters of other languages (Turkish, Russian, Chinese, Hindi, Korean) and broken signs
  select count(*) into n from public.exercises
    where name || coalesce(instructions, '') ~ '[ğışĞİŞ\u0400-\u04FF\u0900-\u097F\u4E00-\u9FFF\uAC00-\uD7AF]';
  insert into test_results(test, pass, note) values ('Names and steps are English only', n = 0, n || ' found');
  select count(*) into n from public.exercises where name <> trim(name) or name ~ '  ';
  select count(*) into m from public.exercises where name ~ '\mMale\M';
  insert into test_results(test, pass, note) values ('"Male" stays in 30 names, no extra spaces', n = 0 and m = 30, m || ' / ' || n);
  select count(*) into n from public.exercises where name like '% (Female)' and dataset_id in ('2800', '2801', '2327', '3236');
  select count(*) into m from public.exercises where name ilike '%female%';
  insert into test_results(test, pass, note) values ('"(Female)" stays in the 4 female exercises', n = 4 and m = 4, n || ' / ' || m);
  select count(*) into n from public.exercises where uses_dumbbell <> (equipment = 'dumbbell') or uses_dumbbell <> (dumbbell_count is not null);
  insert into test_results(test, pass, note) values ('Only dumbbell exercises have a number of dumbbells', n = 0, n || ' wrong');

  -- ---------- the overwritten ones ----------
  select count(*) into n from public.routine_exercises x join public.exercises e on e.id = x.exercise_id;
  select count(distinct e.id) into m from public.routine_exercises x join public.exercises e on e.id = x.exercise_id where e.dataset_id is not null;
  insert into test_results(test, pass, note) values ('134 routine lines; 40 of their exercises now come from the dataset', n = 134 and m = 40, n || ' / ' || m);
  select string_agg(name || ' ' || dumbbell_count, ', ' order by name) into msg from public.exercises
    where dataset_id in ('1760', '2808', '0430', '0375', '0832', '0409', '0292', '0297');
  select count(*) into n from public.exercises where dumbbell_count = 1
    and dataset_id in ('1760', '2808', '0430', '0375', '0832', '0409', '0292', '0297');
  insert into test_results(test, pass, note) values ('The approved 1-dumbbell exercises kept their number', n = 8, msg);

  -- ---------- pictures ----------
  select count(*) into n from public.exercises e where e.dataset_id is not null
    and exists (select 1 from storage.objects o where o.bucket_id = 'exercise-media' and o.name = e.image_path and o.metadata ->> 'mimetype' = 'image/jpeg')
    and exists (select 1 from storage.objects o where o.bucket_id = 'exercise-media' and o.name = e.gif_path and o.metadata ->> 'mimetype' = 'image/gif');
  select count(*) into m from storage.buckets where id = 'exercise-media' and not public;
  insert into test_results(test, pass, note) values ('Every picture and GIF is online, in a private folder', n = 1324 and m = 1, n || ' exercises');

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  begin select count(*) into n from storage.objects where bucket_id = 'exercise-media' and name not like 'own/%';
  exception when insufficient_privilege then n := 0; end;
  begin select count(*) into m from public.exercises;
  exception when insufficient_privilege then m := 0; end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in sees no pictures and no exercises', n = 0 and m = 0, n || ' / ' || m);

  -- ---------- a normal user ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from storage.objects where bucket_id = 'exercise-media' and name not like 'own/%';
  select count(*) into m from public.exercises where cardinality(instruction_steps) > 0;
  insert into test_results(test, pass, note) values ('A signed-in user can read them (for the library)', n = 2648 and m = 1318, n || ' files, ' || m || ' with steps');
  update public.exercises set body_part = 'back';
  get diagnostics n = row_count;
  update storage.objects set name = 'TEST' where bucket_id = 'exercise-media';
  get diagnostics m = row_count;
  begin insert into storage.objects (bucket_id, name, owner_id) values ('exercise-media', 'images/TEST.jpg', ua::text); ok := false;
  exception when insufficient_privilege then ok := true; end;
  insert into test_results(test, pass, note) values ('A user cannot change an exercise, nor change or add a picture', n = 0 and m = 0 and ok, n || ' / ' || m);
  begin perform public.admin_save_exercise(null, null, 'TEST x', null, '[]', '{}'); ok := false; exception when insufficient_privilege then ok := true; end;
  insert into test_results(test, pass, note) values ('A user cannot use the save function', ok, null);

  -- ---------- an admin ----------
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  begin insert into storage.objects (bucket_id, name, owner_id) values ('exercise-media', 'images/TEST.jpg', adm::text); ok := false;
  exception when insufficient_privilege then ok := true; end;
  insert into test_results(test, pass, note) values ('An admin cannot add a picture from the page either', ok, null);
  select max(total) into n from public.admin_list_exercises(p_equipment => 'barbell');
  select max(total) into m from public.admin_list_exercises(p_equipment => 'no_dumbbell');
  select max(total) into k from public.admin_list_exercises(p_equipment => 'cable', p_body_part => 'back');
  insert into test_results(test, pass, note) values ('Filters: 154 barbell, 1,041 without dumbbells, cable + back together',
    n = 154 and m = 1041 and k = (select count(*) from public.exercises where equipment = 'cable' and body_part = 'back'), n || ' / ' || m || ' / ' || k);

  e1 := public.admin_save_exercise(null, null, 'TEST Pull', null, '[]',
    '{"equipment":"cable","body_part":"back","target_muscle":"lats","secondary_muscles":[" biceps ",""],"steps":[" Sit down. ","","Pull the bar."]}');
  select * into r from public.admin_list_exercises(p_id => e1);
  d := public.admin_exercise_details(e1);
  insert into test_results(test, pass, note) values ('Admin adds an exercise with equipment, muscles and steps; blanks are left out',
    r.equipment = 'cable' and r.body_part = 'back' and r.target_muscle = 'lats' and r.dumbbell_count is null
    and d -> 'secondary_muscles' = '["biceps"]' and d -> 'steps' = '["Sit down.", "Pull the bar."]'
    and (select instructions from public.exercises where id = e1) = 'Sit down. Pull the bar.', d ->> 'steps');
  perform public.admin_save_exercise(e1, r.updated_at, 'TEST Pull', null, '[]');
  insert into test_results(test, pass, note) values ('Saving without details keeps them',
    (public.admin_exercise_details(e1) -> 'steps') = d -> 'steps' and (select equipment from public.exercises where id = e1) = 'cable', null);
  n := 0;
  foreach d in array array['{"equipment":"dumbbell"}', '{"equipment":"rocket"}', '{"equipment":"cable","body_part":"nose"}',
      '{"equipment":"cable","target_muscle":"nose"}']::jsonb[] loop
    begin perform public.admin_save_exercise(e1, (select updated_at from public.exercises where id = e1), 'TEST Pull', null, '[]', d);
    exception when check_violation then n := n + 1; end;
  end loop;
  begin perform public.admin_save_exercise(e1, (select updated_at from public.exercises where id = e1), 'TEST Pull', 1::smallint, '[]', '{"equipment":"cable"}');
  exception when check_violation then n := n + 1; end;
  insert into test_results(test, pass, note) values ('Refused: dumbbell without a number, a number without dumbbell, unknown equipment, body part or muscle', n = 5, n || ' of 5');

  -- a gym exercise may be in a bodyweight routine, a dumbbell exercise still not
  e1 := public.admin_save_routine(null, null, 'TEST Gym', 'beginner', 'bodyweight', 30::smallint, jsonb_build_array(jsonb_build_object(
    'exercise_id', e1, 'muscle_group', 'Back', 'sets', 3, 'target_min', 10, 'target_max', 12, 'unit', 'reps')), '[]');
  insert into test_results(test, pass, note) values ('An admin can put a gym exercise in a bodyweight routine', e1 is not null, null);
  execute 'reset role';

  -- ---------- clean up ----------
  delete from public.routines where title like 'TEST%';
  delete from public.exercises where name like 'TEST%';
  delete from auth.users where id in (ua, adm);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test') + (select count(*) from public.exercises where name like 'TEST%')
       + (select count(*) from public.routines where title like 'TEST%') into n;
  insert into test_results(test, pass, note) values ('Pretend users and TEST data cleaned up', n = 0 and (select count(*) from public.exercises) = 1338, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
