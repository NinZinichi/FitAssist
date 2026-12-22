-- Step 2.10 checks, Delete account: everything the database keeps about a user goes with the account,
-- other users keep theirs, and the delete-account function may read roles but not change them.
-- (Photos are files, not rows: the function removes them; checked on the emulator.)
-- Creates pretend users, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_10_delete_account.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua uuid := gen_random_uuid();
  ub uuid := gen_random_uuid();
  t record;
  n int; b_before int; b_after int; missing text; left_over text := '';
begin
  -- ---------- every link to an account deletes its rows, also in tables added later ----------
  select string_agg(k.conrelid::regclass::text, ', ') into missing
  from pg_constraint k join pg_class c on c.oid = k.conrelid
  where k.contype = 'f' and k.confrelid = 'auth.users'::regclass
    and c.relnamespace = 'public'::regnamespace and k.confdeltype <> 'c'
    -- a food or dish stays when the admin who added it is deleted; only the link is emptied (3.3, 3.4)
    and not (k.conname in ('foods_added_by_fkey', 'dishes_added_by_fkey', 'exercises_added_by_fkey', 'routines_added_by_fkey', 'rag_documents_added_by_fkey') and k.confdeltype = 'n');
  insert into test_results(test, pass, note) values ('Every table linked to an account deletes with it', missing is null, coalesce('not: ' || missing, 'all'));

  select string_agg(c.relname, ', ') into missing
  from pg_attribute a join pg_class c on c.oid = a.attrelid
  where a.attname = 'user_id' and c.relkind = 'r' and c.relnamespace = 'public'::regnamespace
    and not exists (select 1 from pg_constraint k where k.conrelid = c.oid and k.contype = 'f'
                    and k.confrelid = 'auth.users'::regclass and k.conkey = array[a.attnum]);
  insert into test_results(test, pass, note) values ('Every table with a user_id is linked to an account', missing is null, coalesce('not: ' || missing, 'all'));

  -- ---------- two pretend users with profile details ----------
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub, 'authenticated', 'authenticated', 'test-b@fitassist.test',
       '{"first_name":"TEST","last_name":"B"}', now(), now());
  insert into public.body_weights (user_id, weight_kg) values (ua, 70), (ub, 60);
  insert into public.user_pain_areas (user_id, pain_area)
    select u, (select code from public.pain_areas order by code limit 1) from unnest(array[ua, ub]) u;
  insert into public.user_allergies (user_id, allergen)
    select u, (select code from public.allergens order by code limit 1) from unnest(array[ua, ub]) u;
  select count(*) into n from public.profiles p join public.user_roles r on r.user_id = p.id
    join public.body_weights w on w.user_id = p.id join public.user_pain_areas pa on pa.user_id = p.id
    join public.user_allergies al on al.user_id = p.id where p.id in (ua, ub);
  insert into test_results(test, pass, note) values ('Both have a profile, role, weight, pain area and allergy', n = 2, n || ' of 2');

  -- ---------- delete A: nothing of A is left in any table; B is untouched ----------
  b_before := 0;
  for t in select c.oid::regclass as tbl, a.attname as col from pg_attribute a join pg_class c on c.oid = a.attrelid
           where c.relkind = 'r' and c.relnamespace = 'public'::regnamespace
             and (a.attname = 'user_id' or (c.relname = 'profiles' and a.attname = 'id')) loop
    execute format('select count(*) from %s where %I = $1', t.tbl, t.col) into n using ub;
    b_before := b_before + n;
  end loop;

  delete from auth.users where id = ua;

  b_after := 0;
  for t in select c.oid::regclass as tbl, a.attname as col from pg_attribute a join pg_class c on c.oid = a.attrelid
           where c.relkind = 'r' and c.relnamespace = 'public'::regnamespace
             and (a.attname = 'user_id' or (c.relname = 'profiles' and a.attname = 'id')) loop
    execute format('select count(*) from %s where %I = $1', t.tbl, t.col) into n using ua;
    if n > 0 then left_over := left_over || t.tbl || ' '; end if;
    execute format('select count(*) from %s where %I = $1', t.tbl, t.col) into n using ub;
    b_after := b_after + n;
  end loop;
  insert into test_results(test, pass, note) values ('Deleting an account empties every user table', left_over = '', coalesce(nullif(left_over, ''), 'nothing left'));
  insert into test_results(test, pass, note) values ('Another user keeps everything', b_after = b_before and b_after >= 5, b_after || ' of ' || b_before || ' rows');

  -- ---------- the delete-account function's access ----------
  insert into test_results(test, pass, note) values ('The function can read roles but not change them',
    has_table_privilege('service_role', 'public.user_roles', 'select')
    and not has_table_privilege('service_role', 'public.user_roles', 'insert, update, delete'), '');

  delete from auth.users where id = ub;
  select count(*) into n from auth.users where email like 'test-%@fitassist.test';
  insert into test_results(test, pass, note) values ('Pretend users cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
