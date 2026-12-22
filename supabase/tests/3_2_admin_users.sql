-- Step 3.2 checks, Web Admin Users page: the list (search, filters, pages), admins only view other people's
-- accounts, roles change only through the server's functions, and there is always at least one admin.
-- Creates pretend users, then deletes them. The "last admin" check changes the real roles inside a step that is
-- always undone, so the real admins are never touched.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/3_2_admin_users.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
-- The Dashboard's meals total (3.7) never goes down, so it is put back at the end of this check.
create temp table if not exists meals_before (n bigint);
truncate meals_before;
insert into meals_before select meals_logged from public.app_totals for update;
grant insert on test_results to authenticated, service_role;   -- results are written while acting as them
grant usage on sequence test_results_n_seq to authenticated, service_role;

do $$
declare
  ua uuid := gen_random_uuid();  ub uuid := gen_random_uuid();
  a1 uuid := gen_random_uuid();  a2 uuid := gen_random_uuid();  fresh uuid := gen_random_uuid();
  today date := public.ph_today();
  n int; m int; ok boolean; msg text; r record; admins_before int;
begin
  select count(*) into admins_before from public.user_roles where role = 'admin';

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at, last_sign_in_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-ana@fitassist.test',
       '{"first_name":"TESTAna","middle_name":"Reyes","last_name":"Cruz"}', now(), now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub, 'authenticated', 'authenticated', 'test-ben@fitassist.test',
       '{"first_name":"TESTBen","last_name":"Lim"}', now(), now(), null, null),
    ('00000000-0000-0000-0000-000000000000', a1, 'authenticated', 'authenticated', 'test-admin1@fitassist.test',
       '{"first_name":"TESTAdmin","last_name":"One"}', now(), now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', a2, 'authenticated', 'authenticated', 'test-admin2@fitassist.test',
       '{"first_name":"TESTAdmin","last_name":"Two"}', now(), now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', fresh, 'authenticated', 'authenticated', 'test-fresh@fitassist.test',
       '{"first_name":"TESTFresh","last_name":"New"}', now(), now(), now(), null);
  update public.user_roles set role = 'admin' where user_id in (a1, a2);   -- as the database owner
  -- A turns 26 today; B has no answers yet
  update public.profiles set sex = 'female', birthdate = (today - interval '26 years')::date, height_cm = 160,
    activity_factor = 1.2, goal = 'fat_loss', fitness_level = 'beginner', equipment = 'bodyweight', days_per_week = 7
    where id = ua;
  insert into public.body_weights (user_id, weight_kg) values (ua, 60);

  -- A logs a meal and a workout
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.food_logs (meal, food_id, grams) values ('lunch', (select id from public.foods where fct_id = 'A001'), 100);
  insert into public.workout_logs (routine_id, started_at, completed_at)
    values ((select id from public.routines where fitness_level = 'beginner' and equipment = 'bodyweight'), now() - interval '40 minutes', now());
  perform public.ensure_daily_target();
  begin
    perform public.admin_list_users();
    ok := false; msg := 'was allowed';
  exception when insufficient_privilege then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A normal user cannot use the list', ok, msg);

  -- ================= AS AN ADMIN: THE LIST =================
  perform set_config('request.jwt.claims', json_build_object('sub', a1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  select count(*) filter (where id in (ua, ub, fresh)), count(*) filter (where role <> 'client') into n, m
    from public.admin_list_users(p_role => 'client', p_search => 'test-', p_limit => 50);
  insert into test_results(test, pass, note) values ('Users list: users only', n = 3 and m = 0, n || ' users, ' || m || ' admins');
  select count(*) into n from public.admin_list_users(p_role => 'admin', p_search => 'testadmin') where role = 'admin';
  insert into test_results(test, pass, note) values ('Admins list: admins only', n = 2, n || ' of 2');

  select * into r from public.admin_list_users(p_id => ua);
  insert into test_results(test, pass, note) values ('One account: age, answers, confirmed email and join date',
    r.age = 26 and r.sex = 'female' and r.goal = 'fat_loss' and r.fitness_level = 'beginner' and r.email_confirmed and r.joined_on = today,
    'age ' || r.age);
  select * into r from public.admin_list_users(p_id => ub);
  insert into test_results(test, pass, note) values ('Unfinished sign-up: not confirmed, answers empty',
    not r.email_confirmed and r.age is null and r.goal is null, '');

  select count(*) into n from public.admin_list_users(p_search => '  testana   CRUZ ');
  select count(*) into m from public.admin_list_users(p_search => 'test-ana@fit');
  insert into test_results(test, pass, note) values ('Search by words of the name, any case, and by email', n = 1 and m = 1, n || ' / ' || m);
  select count(*) into n from public.admin_list_users(p_search => 'test%ana');
  insert into test_results(test, pass, note) values ('Search signs like % are plain text', n = 0, n || ' found');

  select (select count(*) from public.admin_list_users(p_search => 'testana', p_age => '26+'))
       + (select count(*) from public.admin_list_users(p_search => 'testana', p_sex => 'female', p_goal => 'fat_loss', p_level => 'beginner')) into n;
  select (select count(*) from public.admin_list_users(p_search => 'testana', p_age => '18-25'))
       + (select count(*) from public.admin_list_users(p_search => 'testana', p_sex => 'male'))
       + (select count(*) from public.admin_list_users(p_search => 'testana', p_goal => 'muscle_gain'))
       + (select count(*) from public.admin_list_users(p_search => 'testana', p_level => 'advanced'))
       + (select count(*) from public.admin_list_users(p_search => 'testben', p_age => '26+')) into m;
  insert into test_results(test, pass, note) values ('Filters: sex, age, goal and level', n = 2 and m = 0, n || ' of 2 kept, ' || m || ' wrong');

  select count(*), max(total) into n, m from public.admin_list_users(p_search => 'fitassist.test', p_limit => 2, p_offset => 4);
  insert into test_results(test, pass, note) values ('Pages: the third page of 2 has 1 of 5', n = 1 and m = 5, n || ' row, total ' || m);

  -- ================= VIEW ONLY =================
  update public.profiles set first_name = 'CHANGED' where id = ua;
  get diagnostics n = row_count;
  update public.profiles set first_name = 'TESTAdmin' where id = a1;
  get diagnostics m = row_count;
  insert into test_results(test, pass, note) values ('An admin cannot edit a user''s profile, only their own', n = 0 and m = 1, n || ' / ' || m);
  select (select count(*) from public.food_logs where user_id = ua) + (select count(*) from public.workout_logs where user_id = ua)
       + (select count(*) from public.workout_sets where user_id = ua) into n;
  select (select count(*) from public.body_weights where user_id = ua) + (select count(*) from public.daily_targets where user_id = ua) into m;
  insert into test_results(test, pass, note) values ('An admin cannot read food logs and workouts; weight and target yes', n = 0 and m = 2, n || ' logs, ' || m || ' of 2');

  -- ================= ROLES =================
  msg := '';
  begin update public.user_roles set role = 'admin' where user_id = ua; msg := msg || 'update '; exception when insufficient_privilege then null; end;
  begin insert into public.user_roles (user_id, role) values (ua, 'admin'); msg := msg || 'insert '; exception when insufficient_privilege then null; end;
  begin delete from public.user_roles where user_id = a2; msg := msg || 'delete '; exception when insufficient_privilege then null; end;
  begin perform public.set_new_account_admin(a1, fresh); msg := msg || 'to admin '; exception when insufficient_privilege then null; end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An admin cannot change roles around the server', msg = '', coalesce(nullif(msg, ''), 'all refused'));

  execute 'set local role service_role';
  begin perform public.set_new_account_admin(a1, ua); ok := false; exception when others then ok := sqlerrm like 'Only a new account%'; msg := sqlerrm; end;
  insert into test_results(test, pass, note) values ('An existing user can never become an admin', ok, msg);
  begin perform public.set_new_account_admin(ua, fresh); ok := false; exception when insufficient_privilege then ok := true; end;
  insert into test_results(test, pass, note) values ('A normal user cannot be the one asking', ok, '');
  perform public.set_new_account_admin(a1, fresh);
  begin perform public.set_new_account_admin(fresh, a2); ok := false; exception when insufficient_privilege then ok := true; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', fresh, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform public.admin_list_users(); ok := false; exception when insufficient_privilege then null; end;
  begin update public.user_roles set must_change_password = false where user_id = fresh; ok := false; exception when insufficient_privilege then null; end;
  select count(*) into n from public.profiles where id <> fresh;
  ok := ok and n = 0 and not public.is_admin();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Default password still in use: no admin power at all', ok, n || ' other profiles seen');
  update auth.users set last_sign_in_at = now() where id = fresh;   -- logging in alone changes nothing
  select must_change_password into ok from public.user_roles where user_id = fresh;
  update auth.users set encrypted_password = 'TEST-new' where id = fresh;
  execute 'set local role authenticated';
  ok := ok and public.is_admin();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Saving a new password switches the admin on', ok, '');
  insert into test_results(test, pass, note) values ('An admin stays an admin: nothing changes the role back',
    not exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname = 'change_admin_to_user')
    and (select count(*) from public.user_roles where user_id in (a1, a2, fresh) and role = 'admin') = 3, '');

  -- ================= DELETING ANOTHER ADMIN (undone: the account is used again below) =================
  begin
    delete from auth.users where id = fresh;
    perform set_config('request.jwt.claims', json_build_object('sub', fresh, 'role', 'authenticated')::text, true);
    execute 'set local role authenticated';
    ok := not public.is_admin();   -- their sign-in may still be open somewhere
    select count(*) into n from public.profiles;
    begin perform public.admin_list_users(); ok := false; exception when insufficient_privilege then null; end;
    execute 'reset role';
    ok := ok and n = 0 and not exists (select 1 from public.user_roles where user_id = fresh);
    raise exception 'undo' using errcode = 'P9999';
  exception when sqlstate 'P9999' then null;
  end;
  insert into test_results(test, pass, note) values ('Another admin can be deleted directly and loses the power at once', ok, n || ' profiles seen');

  -- ================= THE LAST ADMIN (always undone) =================
  begin
    update public.user_roles set role = 'client' where role = 'admin' and user_id not in (a1, fresh);
    update public.user_roles set must_change_password = true where user_id = fresh;   -- does not count as an admin
    begin update public.user_roles set role = 'client' where user_id = a1; ok := false;
    exception when others then ok := sqlerrm like 'The last admin%'; msg := sqlerrm; end;
    begin delete from auth.users where id = a1; ok := false;
    exception when others then ok := ok and sqlerrm like 'The last admin%'; end;
    update public.user_roles set role = 'admin' where user_id = a2;
    begin update public.user_roles set role = 'client' where role = 'admin'; ok := false;   -- both at once
    exception when others then ok := ok and sqlerrm like 'The last admin%'; end;
    raise exception 'undo' using errcode = 'P9999';
  exception when sqlstate 'P9999' then null;
  end;
  insert into test_results(test, pass, note) values ('The last admin cannot be changed or deleted, also not two at once', ok, msg);

  -- ---------- clean up ----------
  delete from auth.users where id in (ua, ub, a1, a2, fresh);
  select count(*) into n from auth.users where email like 'test-%@fitassist.test';
  select count(*) into m from public.user_roles where role = 'admin';
  insert into test_results(test, pass, note) values ('Pretend users cleaned up, real admins untouched', n = 0 and m = admins_before, n || ' left');
end;
$$;

update public.app_totals set meals_logged = (select n from meals_before) where id;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
