-- Tweak 2 checks: admins' own exercise pictures.
-- Creates pretend users and TEST exercises, then deletes them. Pretend file rows are undone at once (no real files).
-- Run: supabase db query --remote --yes -o table -f supabase/tests/t2_own_pictures.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
grant insert on test_results to authenticated;
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua uuid := gen_random_uuid();  adm uuid := gen_random_uuid();
  n int; ok boolean; ok2 boolean; e1 bigint; v timestamptz; d jsonb; g text; x jsonb;
begin
  select count(*) into n from storage.buckets where id = 'exercise-media' and not public and file_size_limit = 5242880
    and allowed_mime_types @> array['image/jpeg', 'image/png', 'image/webp', 'image/gif'] and cardinality(allowed_mime_types) = 4;
  insert into test_results(test, pass, note) values ('Private folder: up to 5 MB, only JPG, PNG, WebP and GIF', n = 1, null);

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  -- ---------- a normal user, then someone not signed in ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin insert into storage.objects (bucket_id, name, owner_id) values ('exercise-media', 'own/test.jpg', ua::text); ok := false;
  exception when insufficient_privilege then ok := true; end;
  insert into test_results(test, pass, note) values ('A user cannot add a picture', ok, null);
  update public.exercises set picture_hidden = true, own_picture_path = null;
  get diagnostics n = row_count;
  insert into test_results(test, pass, note) values ('A user cannot change which picture is shown', n = 0, n::text);
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  begin insert into storage.objects (bucket_id, name) values ('exercise-media', 'own/test.jpg'); ok := false;
  exception when insufficient_privilege then ok := true; end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in cannot add a picture', ok, null);
  select count(*) into n from pg_policies where schemaname = 'storage' and tablename = 'objects' and cmd = 'DELETE'
    and qual like '%exercise-media%' and qual like '%own%' and qual like '%is_admin%';
  select not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects' and cmd in ('UPDATE', 'ALL')
    and coalesce(qual, '') || coalesce(with_check, '') like '%exercise-media%') into ok;
  insert into test_results(test, pass, note) values ('Only admins delete, only in "own"; nobody overwrites a file', n = 1 and ok, null);

  -- ---------- an admin ----------
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('exercise-media', 'own/test.jpg', adm::text);
    raise exception 'undo';
  exception when insufficient_privilege then ok := false; when raise_exception then ok := true; end;
  begin insert into storage.objects (bucket_id, name, owner_id) values ('exercise-media', 'videos/test.gif', adm::text); ok2 := false;
  exception when insufficient_privilege then ok2 := true; end;
  insert into test_results(test, pass, note) values ('An admin adds pictures in "own", not among the Gym visual ones', ok and ok2, null);

  e1 := public.admin_save_exercise(null, null, 'TEST Picture', null, '[]',
    '{"equipment":"cable","picture":{"own":"own/test-1.gif","credit":" TEST team ","hidden":false}}');
  d := public.admin_exercise_details(e1);
  insert into test_results(test, pass, note) values ('A new exercise is saved with its picture and maker',
    d ->> 'own_picture_path' = 'own/test-1.gif' and d ->> 'picture_credit' = 'TEST team' and not (d ->> 'picture_hidden')::boolean, d ->> 'picture_credit');
  select updated_at into v from public.exercises where id = e1;
  perform public.admin_save_exercise(e1, v, 'TEST Picture', null, '[]', '{"equipment":"cable"}');
  insert into test_results(test, pass, note) values ('Saving without a picture part keeps the picture',
    public.admin_exercise_details(e1) ->> 'own_picture_path' = 'own/test-1.gif', null);
  begin perform public.admin_save_exercise(e1, v - interval '1 second', 'TEST Picture', null, '[]', '{"picture":{"own":"own/test-2.gif"}}'); ok := false;
  exception when raise_exception then ok := true; end;
  insert into test_results(test, pass, note) values ('Refused when another admin saved first',
    ok and public.admin_exercise_details(e1) ->> 'own_picture_path' = 'own/test-1.gif', null);
  n := 0;
  foreach x in array array['{"own":"videos/x.gif"}', '{"own":"own/x.svg"}', '{"own":"own/../x.gif"}', '{"credit":"TEST"}',
      '{"own":"own/x.gif","hidden":true}']::jsonb[] loop
    begin perform public.admin_save_exercise(e1, (select updated_at from public.exercises where id = e1), 'TEST Picture', null, '[]',
      jsonb_build_object('equipment', 'cable', 'picture', x));
    exception when check_violation then n := n + 1; end;
  end loop;
  insert into test_results(test, pass, note) values ('Refused: another folder, another file type, a maker without a picture, hidden with a picture', n = 5, n || ' of 5');
  execute 'reset role';

  -- a dataset exercise: own picture, removed, original again (all undone)
  begin
    select id, gif_path, updated_at into e1, g, v from public.exercises where dataset_id is not null and own_picture_path is null and not picture_hidden
      and not uses_dumbbell order by id desc limit 1;
    execute 'set local role authenticated';
    perform public.admin_save_exercise(e1, v, 'TEST Original', null, '[]', '{"picture":{"own":"own/test-3.png"}}');
    ok := public.admin_exercise_details(e1) ->> 'gif_path' = g;
    perform public.admin_save_exercise(e1, (select updated_at from public.exercises where id = e1), 'TEST Original', null, '[]', '{"picture":{"hidden":true}}');
    d := public.admin_exercise_details(e1);
    ok := ok and d ->> 'gif_path' = g and (d ->> 'picture_hidden')::boolean and d ->> 'own_picture_path' is null;
    perform public.admin_save_exercise(e1, (select updated_at from public.exercises where id = e1), 'TEST Original', null, '[]', '{"picture":{}}');
    d := public.admin_exercise_details(e1);
    ok := ok and d ->> 'gif_path' = g and not (d ->> 'picture_hidden')::boolean;
    raise exception 'undo';
  exception when raise_exception then null; end;
  insert into test_results(test, pass, note) values ('The Gym visual picture is kept and can come back', ok, null);

  -- ---------- clean up ----------
  execute 'reset role';
  delete from public.exercises where name like 'TEST%';
  delete from auth.users where id in (ua, adm);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test') + (select count(*) from public.exercises where name like 'TEST%')
       + (select count(*) from storage.objects where bucket_id = 'exercise-media' and name like 'own/test%') into n;
  insert into test_results(test, pass, note) values ('Pretend users and TEST data cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
