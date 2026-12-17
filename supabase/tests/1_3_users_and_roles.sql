-- Step 1.3 checks: users and roles.
-- Creates 3 pretend users (TEST A, TEST B, TEST ADMIN), runs the checks
-- while acting as each of them, then deletes them. Leaves no data behind.
-- Run: supabase db query --remote --yes -f supabase/tests/1_3_users_and_roles.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua  uuid := gen_random_uuid();
  ub  uuid := gen_random_uuid();
  adm uuid := gen_random_uuid();
  n   int;
  ok  boolean;
  msg text;
begin
  -- ---------- setup: 3 pretend users ----------
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',     '{"first_name":"TEST","last_name":"A"}',     now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub,  'authenticated', 'authenticated', 'test-b@fitassist.test',     '{"first_name":"TEST","last_name":"B"}',     now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test', '{"first_name":"TEST","last_name":"ADMIN"}', now(), now());

  select count(*) into n from public.profiles where id in (ua, ub, adm) and full_name like 'TEST %';
  insert into test_results(test, pass, note) values ('Sign-up makes a profile for each new user', n = 3, n || ' of 3');

  select count(*) into n from public.user_roles where user_id in (ua, ub, adm) and role = 'client';
  insert into test_results(test, pass, note) values ('New users start as normal users (client)', n = 3, n || ' of 3');

  update public.user_roles set role = 'admin' where user_id = adm;   -- done by the database owner, like the real admin setup

  -- ---------- acting as TEST A ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  -- under 18 is rejected
  begin
    update public.profiles set birthdate = (public.ph_today() - interval '18 years' + interval '1 day')::date where id = ua;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Birthdate one day short of 18 is rejected', ok, msg);
  execute 'set local role authenticated';

  -- exactly 18 today is accepted
  begin
    update public.profiles set birthdate = (public.ph_today() - interval '18 years')::date where id = ua;
    get diagnostics n = row_count; ok := (n = 1); msg := n || ' row saved';
  exception when others then ok := false; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Turning 18 today is accepted', ok, msg);
  execute 'set local role authenticated';

  -- can't make themselves admin (update)
  begin
    update public.user_roles set role = 'admin' where user_id = ua;
    get diagnostics n = row_count; ok := (n = 0); msg := n || ' rows changed';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot change own role to admin', ok, msg);
  execute 'set local role authenticated';

  -- can't make themselves admin (new row)
  begin
    insert into public.user_roles(user_id, role) values (ua, 'admin');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot add an admin role for themselves', ok, msg);
  execute 'set local role authenticated';

  -- can't see TEST B's profile
  select count(*) into n from public.profiles where id = ub;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot see another user''s profile', n = 0, n || ' rows seen');
  execute 'set local role authenticated';

  -- can't change TEST B's profile
  begin
    update public.profiles set first_name = 'HACKED' where id = ub;
    get diagnostics n = row_count; ok := (n = 0); msg := n || ' rows changed';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot change another user''s profile', ok, msg);
  execute 'set local role authenticated';

  -- can't change own email copy
  begin
    update public.profiles set email = 'other@fitassist.test' where id = ua;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot change the email stored in the profile', ok, msg);
  execute 'set local role authenticated';

  -- can save own weight
  begin
    insert into public.body_weights(user_id, weight_kg) values (ua, 70.0);
    ok := true; msg := 'saved';
  exception when others then ok := false; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User can save own weight', ok, msg);
  execute 'set local role authenticated';

  -- can't save a weight for TEST B
  begin
    insert into public.body_weights(user_id, weight_kg) values (ub, 80.0);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot save a weight for someone else', ok, msg);

  -- ---------- acting as TEST B ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.body_weights where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user cannot see TEST A''s weights', n = 0, n || ' rows seen');

  -- ---------- acting as TEST ADMIN ----------
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.profiles where id in (ua, ub, adm);
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Admin can see all users'' profiles', n = 3, n || ' of 3 seen');

  -- ---------- not signed in ----------
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  begin
    select count(*) into n from public.profiles;
    ok := (n = 0); msg := n || ' rows seen';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in cannot see profiles', ok, msg);

  -- ---------- photo folder ----------
  select count(*) into n from storage.buckets where id = 'avatars' and public = false;
  insert into test_results(test, pass, note) values ('Private profile-photo folder exists', n = 1, n || ' found');

  -- ---------- deleting an account removes everything ----------
  delete from auth.users where id = ua;
  select (select count(*) from public.profiles where id = ua)
       + (select count(*) from public.user_roles where user_id = ua)
       + (select count(*) from public.body_weights where user_id = ua) into n;
  insert into test_results(test, pass, note) values ('Deleting an account removes its profile, role and weights', n = 0, n || ' rows left');

  -- ---------- clean up ----------
  delete from auth.users where id in (ub, adm);
  select count(*) into n from auth.users where email like 'test-%@fitassist.test';
  insert into test_results(test, pass, note) values ('Pretend users cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
