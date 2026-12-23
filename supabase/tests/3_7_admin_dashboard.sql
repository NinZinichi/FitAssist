-- Step 3.7 checks, Web Admin Dashboard and Admin Profile: only totals and only for admins, the meals total
-- never goes down, an ended login has no admin power, an admin changes only their own name.
-- Creates pretend users, then deletes them. The meals total is put back.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/3_7_admin_dashboard.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
grant insert on test_results to authenticated;   -- results are written while acting as them
grant usage on sequence test_results_n_seq to authenticated;
-- The Dashboard's meals total (3.7) never goes down, so it is put back at the end of this check.
create temp table if not exists meals_before (n bigint);
truncate meals_before;
insert into meals_before select meals_logged from public.app_totals for update;

do $$
declare
  ua uuid := gen_random_uuid();  ub uuid := gen_random_uuid();  uc uuid := gen_random_uuid();
  adm uuid := gen_random_uuid();  s1 uuid := gen_random_uuid();
  today date := public.ph_today();
  a001 bigint;  arroz bigint;  fl bigint;
  d0 record;  d record;  n int;  ok boolean;  msg text;  total bigint;
begin
  select id into a001 from public.foods where fct_id = 'A001';
  -- its own dish: the app may have none (the starting dishes were cleared 2026-12-23)
  insert into public.dishes (name) values ('TEST dashboard dish') returning id into arroz;
  insert into public.dish_ingredients (dish_id, food_id, grams) values (arroz, a001, 100);

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  values
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test', '{}', now(), now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  -- ================= THE NUMBERS =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into d0 from public.admin_dashboard();
  execute 'reset role';
  select count(*) into n from public.user_roles where role = 'client';
  insert into test_results(test, pass, note) values ('Users = normal accounts, without admins', d0.users = n, d0.users || ' users');
  insert into test_results(test, pass, note) values ('Exercises, routines, foods, dishes and notes match the tables',
    d0.exercises = (select count(*) from public.exercises) and d0.routines = (select count(*) from public.routines)
    and d0.foods = (select count(*) from public.foods) and d0.dishes = (select count(*) from public.dishes)
    and d0.notes = (select count(*) from public.rag_documents), concat_ws(' / ', d0.exercises, d0.routines, d0.foods, d0.dishes, d0.notes));
  insert into test_results(test, pass, note) values ('The meals total is a number, never less than the logs that exist',
    d0.meals_logged >= (select count(*) from public.food_logs), '');

  -- A turns 26 tomorrow (still 25), B turned 26 today, C has no answers yet
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  select '00000000-0000-0000-0000-000000000000', x.id, 'authenticated', 'authenticated', x.email, '{"first_name":"TEST"}', now(), now(), now()
  from (values (ua, 'test-a@fitassist.test'), (ub, 'test-b@fitassist.test'), (uc, 'test-c@fitassist.test')) x(id, email);
  update public.profiles set sex = 'male',   birthdate = (today + 1 - interval '26 years')::date where id = ua;
  update public.profiles set sex = 'female', birthdate = (today - interval '26 years')::date where id = ub;
  execute 'set local role authenticated';
  select * into d from public.admin_dashboard();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Male, female and no answer', d.users = d0.users + 3
    and d.male = d0.male + 1 and d.female = d0.female + 1 and d.sex_unknown = d0.sex_unknown + 1, '');
  insert into test_results(test, pass, note) values ('Ages: 25 until the 26th birthday, 26+ from that day, no answer',
    d.age_18_25 = d0.age_18_25 + 1 and d.age_26_up = d0.age_26_up + 1 and d.age_unknown = d0.age_unknown + 1, '');
  insert into test_results(test, pass, note) values ('The parts add up to all users',
    d.male + d.female + d.sex_unknown = d.users and d.age_18_25 + d.age_26_up + d.age_unknown = d.users, '');

  -- ================= MEALS LOGGED =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.food_logs (meal, food_id, grams) values ('lunch', a001, 100) returning id into fl;
  insert into public.food_logs (meal, dish_id, servings) values ('lunch', arroz, 1);
  update public.food_logs set grams = 150 where id = fl;
  execute 'reset role';
  select meals_logged into total from public.app_totals;
  insert into test_results(test, pass, note) values ('A food and a dish count as 2; an edit adds nothing', total = d0.meals_logged + 2, '');
  execute 'set local role authenticated';
  delete from public.food_logs where id = fl;
  execute 'reset role';
  select meals_logged into total from public.app_totals;
  insert into test_results(test, pass, note) values ('Deleting a log does not lower the total', total = d0.meals_logged + 2, '');
  delete from auth.users where id = ua;
  select meals_logged into total from public.app_totals;
  select count(*) into n from public.food_logs where user_id = ua;
  insert into test_results(test, pass, note) values ('Deleting an account removes its logs but does not lower the total',
    total = d0.meals_logged + 2 and n = 0, n || ' logs left');
  select string_agg(column_name, ', ' order by ordinal_position) into msg from information_schema.columns
  where table_schema = 'public' and table_name = 'app_totals';
  insert into test_results(test, pass, note) values ('Only the number is kept: no user, food or date', msg = 'id, meals_logged', msg);

  -- ================= WHO MAY SEE AND CHANGE IT =================
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform public.admin_dashboard(); ok := false; exception when insufficient_privilege then ok := true; end;
  select count(*) into n from public.app_totals;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A normal user is refused and cannot read the total', ok and n = 0, '');
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  n := 0;
  begin update public.app_totals set meals_logged = 0; exception when insufficient_privilege then n := n + 1; end;
  begin delete from public.app_totals; exception when insufficient_privilege then n := n + 1; end;
  select count(*) + n into n from public.food_logs;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An admin cannot change the total, and still sees no food logs', n = 2, '');
  update public.user_roles set must_change_password = true where user_id = adm;
  execute 'set local role authenticated';
  begin perform public.admin_dashboard(); ok := false; exception when insufficient_privilege then ok := true; end;
  execute 'reset role';
  update public.user_roles set must_change_password = false where user_id = adm;
  insert into test_results(test, pass, note) values ('An admin with the default password is refused', ok, '');

  -- ================= AN ENDED LOGIN =================
  insert into auth.sessions (id, user_id, created_at, updated_at) values (s1, adm, now(), now());
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated', 'session_id', s1)::text, true);
  execute 'set local role authenticated';
  select public.is_admin() into ok;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An admin whose login is active is an admin', ok, '');
  delete from auth.sessions where id = s1;
  execute 'set local role authenticated';
  select not public.is_admin() into ok;
  begin perform public.admin_dashboard(); ok := false; exception when insufficient_privilege then null; end;
  select count(*) into n from public.profiles;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('After that login is ended: no admin power, only their own profile', ok and n = 1, n || ' profile');
  insert into auth.sessions (id, user_id, created_at, updated_at) values (s1, ub, now(), now());
  execute 'set local role authenticated';
  select not public.is_admin() into ok;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another person''s login does not count', ok, '');

  -- ================= ADMIN PROFILE =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.profiles set first_name = 'TEST', last_name = 'Named' where id = adm;
  update public.profiles set first_name = 'HACKED' where id = ub;
  n := 0;
  begin update public.profiles set email = 'x@fitassist.test' where id = adm; exception when insufficient_privilege then n := n + 1; end;
  begin update public.user_roles set role = 'client' where user_id = adm; exception when insufficient_privilege then n := n + 1; end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An admin changes their own name, but not another person''s',
    (select full_name from public.profiles where id = adm) = 'TEST Named' and (select first_name from public.profiles where id = ub) = 'TEST', '');
  insert into test_results(test, pass, note) values ('An admin cannot change their role, or their email without the codes', n = 2, n || ' of 2 refused');

  -- ================= CLEAN UP =================
  delete from auth.users where id in (ub, uc, adm);
  delete from public.dishes where id = arroz;
  select (select count(*) from auth.users where email like 'test-%@fitassist.test') + (select count(*) from auth.sessions where id = s1) into n;
  insert into test_results(test, pass, note) values ('Pretend users cleaned up', n = 0, n || ' left');
end;
$$;

update public.app_totals set meals_logged = (select n from meals_before) where id;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
