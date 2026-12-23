-- Step 1.9: whole-database security check.
-- Part 1 reads the database's own settings, so new tables and functions are covered automatically.
-- Part 2 fills one pretend user's data in every table, then tries to reach it as another user.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/1_9_security.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
-- The Dashboard's meals total (3.7) never goes down, so it is put back at the end of this check.
create temp table if not exists meals_before (n bigint);
truncate meals_before;
insert into meals_before select meals_logged from public.app_totals for update;

do $$
declare
  ua    uuid := gen_random_uuid();
  ub    uuid := gen_random_uuid();
  adm   uuid := gen_random_uuid();
  today date := public.ph_today();
  allergy bigint;
  wlog  bigint;
  tbl   text;
  n     int;
  total int;
  before_count int;
  ok    boolean;
  msg   text;
  bad   text;
begin
  -- ================= PART 1: settings =================
  select string_agg(c.relname, ', ') into bad
  from pg_class c join pg_namespace s on s.oid = c.relnamespace
  where s.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity;
  insert into test_results(test, pass, note) values ('Every table has row safety rules (RLS) on',
    bad is null, coalesce('missing: ' || bad, (select count(*) || ' tables checked' from pg_class c join pg_namespace s on s.oid = c.relnamespace where s.nspname = 'public' and c.relkind in ('r', 'p'))));

  select string_agg(c.relname, ', ') into bad
  from pg_class c join pg_namespace s on s.oid = c.relnamespace
  where s.nspname = 'public' and c.relkind in ('r', 'p')
    and not exists (select 1 from pg_policies p where p.schemaname = 'public' and p.tablename = c.relname);
  insert into test_results(test, pass, note) values ('Every table has at least one rule (policy)', bad is null, coalesce('none on: ' || bad, 'ok'));

  select string_agg(distinct table_name || ':' || privilege_type, ', ') into bad
  from information_schema.role_table_grants where table_schema = 'public' and grantee in ('anon', 'PUBLIC');
  select count(*) into n from information_schema.column_privileges where table_schema = 'public' and grantee in ('anon', 'PUBLIC');
  insert into test_results(test, pass, note) values ('Someone not signed in has no access to any table or column',
    bad is null and n = 0, coalesce(bad, '') || ' ' || n || ' column grants');

  select string_agg(distinct tablename || ' (' || policyname || ')', ', ') into bad
  from pg_policies where schemaname in ('public', 'storage') and not (roles <@ array['authenticated']::name[]);
  insert into test_results(test, pass, note) values ('All rules apply to signed-in users only', bad is null, coalesce(bad, 'ok'));

  select string_agg(tablename || ' (' || policyname || ')', ', ') into bad
  from pg_policies
  where schemaname = 'public' and cmd in ('INSERT', 'UPDATE', 'DELETE', 'ALL')
    and coalesce(qual, '') || ' ' || coalesce(with_check, '') !~ '(auth\.uid\(\)|is_admin\(\))';
  insert into test_results(test, pass, note) values ('Every write rule is limited to the owner or the admin', bad is null, coalesce(bad, 'ok'));

  -- Step 2.4 (Allen's decisions 2026-12-18): before signing in, the Create Account screen may ask
  -- "is this email taken?" (yes/no) and Step 5 may search food names. Nothing else.
  select string_agg(p.proname, ', ' order by p.proname) into bad
  from pg_proc p join pg_namespace s on s.oid = p.pronamespace
  where s.nspname = 'public' and has_function_privilege('anon', p.oid, 'execute');
  insert into test_results(test, pass, note) values ('Someone not signed in can run only the email check and food name search',
    bad = 'email_is_taken, search_foods_public', coalesce(bad, 'none'));

  select string_agg(p.proname, ', ' order by p.proname) into msg
  from pg_proc p join pg_namespace s on s.oid = p.pronamespace
  where s.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'execute');
  insert into test_results(test, pass, note) values ('Signed-in users can run only the 52 intended functions (21 for the Web Admin, which refuse everyone else; 4 are yes/no plate and portion checks; 2 food searches; 2 allergen lists; 5 dish lookups; 5 for the AI coach; 3 for workouts)',
    msg = 'admin_dashboard, admin_delete_dish, admin_delete_exercise, admin_delete_food, admin_delete_note, admin_delete_routine, admin_dish_lines, admin_dish_preview, admin_exercise_details, admin_food_uses, admin_list_dishes, admin_list_exercises, admin_list_foods, admin_list_notes, admin_list_routines, admin_list_users, admin_save_dish, admin_save_exercise, admin_save_food, admin_save_note, admin_save_routine, bmi_category, coach_count_question, coach_foods_in_question, coach_meal_foods, coach_save_exchange, dish_allergen_codes, dish_total, dish_total_allergens, dish_values, dumbbell_plates_loadable, dumbbell_plates_ok, dumbbell_weights_ok, email_is_taken, ensure_daily_target, food_allergen_codes, get_body_stats, is_admin, my_program, ph_today, plates_fit, portions_ok, recent_foods, recommended_dishes, save_conditions, save_onboarding, save_workout, search_dishes, search_foods, search_foods_public, search_rag_documents, start_workout', msg);

  select string_agg(p.proname, ', ') into bad
  from pg_proc p join pg_namespace s on s.oid = p.pronamespace
  where s.nspname = 'public'
    and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) x where x like 'search_path=%');
  insert into test_results(test, pass, note) values ('Every function has a fixed search path', bad is null, coalesce(bad, 'ok'));

  select string_agg(c.conrelid::regclass::text, ', ') into bad
  from pg_constraint c
  where c.contype = 'f' and c.confrelid = 'auth.users'::regclass and c.confdeltype <> 'c'
    -- what an admin added stays when that admin is deleted; only the link is emptied (3.3 to 3.6)
    and not (c.conname in ('foods_added_by_fkey', 'dishes_added_by_fkey', 'exercises_added_by_fkey', 'routines_added_by_fkey', 'rag_documents_added_by_fkey') and c.confdeltype = 'n')
    and c.connamespace = 'public'::regnamespace;
  select count(*) into n from pg_constraint c
  where c.contype = 'f' and c.confrelid = 'auth.users'::regclass and c.connamespace = 'public'::regnamespace;
  insert into test_results(test, pass, note) values ('Every link to a user account is removed when the account is deleted',
    bad is null and n > 0, coalesce('not removed: ' || bad, n || ' links checked'));

  select string_agg(id || case when public then ' is public' else '' end
                    || case when file_size_limit is null then ' has no size limit' else '' end
                    || case when allowed_mime_types is null then ' allows any file type' else '' end, '; ') into bad
  from storage.buckets where public or file_size_limit is null or allowed_mime_types is null;
  insert into test_results(test, pass, note) values ('Photo folders are private, with a size limit and pictures only', bad is null, coalesce(bad, 'ok'));

  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.foods where name like 'TEST%')
       + (select count(*) from public.exercises where name like 'TEST%') into n;
  insert into test_results(test, pass, note) values ('No leftover TEST users or TEST data before starting', n = 0, n || ' found');

  -- ================= PART 2: pretend users =================
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub,  'authenticated', 'authenticated', 'test-b@fitassist.test',
       '{"first_name":"TEST","last_name":"B"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;
  update public.profiles set sex = 'male', birthdate = (today - interval '30 years')::date, height_cm = 170,
    activity_factor = 1.2, goal = 'general_fitness', fitness_level = 'beginner', equipment = 'bodyweight',
    days_per_week = 7 where id = ua;   -- 7 days: every day is a training day (weekly schedule, 2.6)

  -- TEST A fills one row in every kind of personal data (as TEST A)
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.body_weights (user_id, weight_kg) values (ua, 70);
  insert into public.user_pain_areas (user_id, pain_area) values (ua, 'knee');
  insert into public.user_allergies (user_id, other_name) values (ua, 'TEST allergy') returning id into allergy;
  insert into public.user_avoided_foods (user_allergy_id, user_id, food_id)
    values (allergy, ua, (select id from public.foods where fct_id = 'A001'));
  insert into public.food_logs (meal, food_id, grams) values ('lunch', (select id from public.foods where fct_id = 'A001'), 100);
  insert into public.workout_logs (routine_id, started_at, completed_at)
    values ((select id from public.routines where fitness_level = 'beginner' and equipment = 'bodyweight'),
            now() - interval '40 minutes', now()) returning id into wlog;
  insert into public.workout_sets (workout_log_id, position, set_number, exercise_id, actual_value)
    values (wlog, 1, 1, (select id from public.exercises where name = 'Potty Squat'), 12);
  perform public.ensure_daily_target();
  perform public.coach_count_question();   -- AI coach question counter (2.9)
  perform public.coach_save_exchange(null, 'TEST chat', 'TEST question', 'TEST answer');   -- chat history (2.9b)
  execute 'reset role';

  -- a workout that was started and not finished (3.5)
  insert into public.workout_starts
    select ua, r.id, r.fitness_level, r.equipment, 7, r.day_number, r.title, 1, 1, '[]', now() from public.routines r
    where r.fitness_level = 'beginner' and r.equipment = 'bodyweight' and r.day_number = 1;

  -- every table with a user_id column must now hold TEST A data (so the next checks mean something)
  bad := null; total := 0;
  for tbl in
    select c.table_name from information_schema.columns c
    join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name
    where c.table_schema = 'public' and c.column_name = 'user_id' and t.table_type = 'BASE TABLE'
    order by 1
  loop
    execute format('select count(*) from public.%I where user_id = $1', tbl) into n using ua;
    total := total + n;
    if n = 0 then bad := coalesce(bad || ', ', '') || tbl; end if;
  end loop;
  insert into test_results(test, pass, note) values ('TEST A has data in every personal table', bad is null,
    coalesce('empty: ' || bad, total || ' rows'));
  before_count := total;

  -- ---------- as TEST B: try to read, change and delete TEST A's data in every table ----------
  bad := null;
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  for tbl in
    select c.table_name from information_schema.columns c
    join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name
    where c.table_schema = 'public' and c.column_name = 'user_id' and t.table_type = 'BASE TABLE'
    order by 1
  loop
    execute 'set local role authenticated';
    execute format('select count(*) from public.%I where user_id = $1', tbl) into n using ua;
    if n > 0 then bad := coalesce(bad || ', ', '') || tbl || ' (read ' || n || ')'; end if;
    begin
      execute format('update public.%I set user_id = user_id where user_id = $1', tbl) using ua;
      get diagnostics n = row_count;
      if n > 0 then bad := coalesce(bad || ', ', '') || tbl || ' (changed ' || n || ')'; end if;
    exception when insufficient_privilege then null;   -- not allowed at all: fine
    end;
    begin
      execute format('delete from public.%I where user_id = $1', tbl) using ua;
      get diagnostics n = row_count;
      if n > 0 then bad := coalesce(bad || ', ', '') || tbl || ' (deleted ' || n || ')'; end if;
    exception when insufficient_privilege then null;
    end;
    execute 'reset role';
  end loop;
  insert into test_results(test, pass, note) values ('Another user cannot read, change or delete TEST A''s data in any table',
    bad is null, coalesce(bad, 'all blocked'));

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.profiles;
  update public.profiles set first_name = 'HACKED' where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user sees only their own profile and cannot edit TEST A''s',
    n = 1 and (select first_name from public.profiles where id = ua) = 'TEST', n || ' profile(s) seen');

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    update public.user_roles set role = 'admin' where user_id = ub;
  exception when others then null;
  end;
  begin
    insert into public.user_roles (user_id, role) values (ub, 'admin');
  exception when others then null;
  end;
  select public.is_admin() into ok;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A user cannot make themselves admin',
    not ok and (select role from public.user_roles where user_id = ub) = 'client',
    'role: ' || (select role from public.user_roles where user_id = ub));

  -- ---------- as the admin: can read everyone's data, except the coach chats, food logs and workouts (Allen, 2026-12-21) ----------
  bad := null;
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  for tbl in
    select c.table_name from information_schema.columns c
    join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name
    where c.table_schema = 'public' and c.column_name = 'user_id' and t.table_type = 'BASE TABLE'
    order by 1
  loop
    execute 'set local role authenticated';
    execute format('select count(*) from public.%I where user_id = $1', tbl) into n using ua;
    execute 'reset role';
    if tbl in ('coach_chats', 'coach_messages', 'food_logs', 'workout_logs', 'workout_sets', 'workout_starts') then
      if n > 0 then bad := coalesce(bad || ', ', '') || tbl || ' (must be private)'; end if;
    elsif n = 0 then bad := coalesce(bad || ', ', '') || tbl; end if;
  end loop;
  insert into test_results(test, pass, note) values ('The admin can read TEST A''s data in every table except the private coach chats, food logs and workouts', bad is null, coalesce('wrong: ' || bad, 'ok'));

  -- ---------- nothing of TEST A's was changed ----------
  total := 0;
  for tbl in
    select c.table_name from information_schema.columns c
    join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name
    where c.table_schema = 'public' and c.column_name = 'user_id' and t.table_type = 'BASE TABLE'
  loop
    execute format('select count(*) from public.%I where user_id = $1', tbl) into n using ua;
    total := total + n;
  end loop;
  insert into test_results(test, pass, note) values ('TEST A''s data is all still there', total = before_count,
    total || ' of ' || before_count || ' rows');

  -- ---------- deleting the account removes everything ----------
  delete from auth.users where id = ua;
  total := 0;
  for tbl in
    select c.table_name from information_schema.columns c
    join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name
    where c.table_schema = 'public' and c.column_name = 'user_id' and t.table_type = 'BASE TABLE'
  loop
    execute format('select count(*) from public.%I where user_id = $1', tbl) into n using ua;
    total := total + n;
  end loop;
  total := total + (select count(*) from public.profiles where id = ua);
  insert into test_results(test, pass, note) values ('Deleting TEST A''s account removes all of their data', total = 0, total || ' rows left');

  -- ---------- clean up ----------
  delete from auth.users where id in (ub, adm);
  select count(*) into n from auth.users where email like 'test-%@fitassist.test';
  insert into test_results(test, pass, note) values ('Pretend users cleaned up', n = 0, n || ' left');
end;
$$;

update public.app_totals set meals_logged = (select n from meals_before) where id;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
