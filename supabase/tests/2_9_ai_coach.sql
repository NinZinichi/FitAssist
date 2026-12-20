-- Step 2.9 checks, AI coach: the RAG notes table (rag_documents) and its keyword search, the
-- questions-per-day counter (coach_usage), and the two FNRI food lookups the coach uses.
-- Creates pretend users and TEST notes, checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_9_ai_coach.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
grant insert on test_results to authenticated;
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua    uuid := gen_random_uuid();
  ub    uuid := gen_random_uuid();
  adm   uuid := gen_random_uuid();
  allergy bigint;
  n     int;
  ok    boolean;
  msg   text;
  m     int;
  real_on text[];
begin
  select count(*) into n from public.rag_documents where name like 'test-%';
  select n + count(*) into n from auth.users where email like 'test-%@fitassist.test';
  insert into test_results(test, pass, note) values ('No leftover TEST notes or users before starting', n = 0, n || ' found');

  -- The real notes are switched off during the checks (so only TEST notes can be found) and
  -- switched back on at the end.
  select coalesce(array_agg(name), '{}') into real_on from public.rag_documents where active;
  update public.rag_documents set active = false where active;

  -- TEST notes
  insert into public.rag_documents (name, title, body, source) values
    ('test-protein', 'TEST Protein per goal', 'Daily protein (meat, fish, karne) = body weight x 1.6 g for fat loss.', 'TEST'),
    ('test-rest',    'TEST Rest days',        'Rest days (pahinga) pass by themselves.', 'TEST'),
    ('test-burn',    'TEST Calories burned',  'Calories burned = MET x body weight x hours. Protein is not used here.', 'TEST'),
    ('test-off',     'TEST Hidden note',      'Protein protein protein, but this note is switched off.', 'TEST');
  update public.rag_documents set active = false where name = 'test-off';

  begin
    insert into public.rag_documents (name, title, body, source) values ('Test Bad Name!', 'x', 'x', 'x');
    ok := false;
  exception when check_violation then ok := true;
  end;
  insert into test_results(test, pass, note) values ('A note''s name must be lowercase words joined by dashes', ok, '');

  begin
    insert into public.rag_documents (name, title, body, source) values ('test-protein', 'x', 'x', 'x');
    ok := false;
  exception when unique_violation then ok := true;
  end;
  insert into test_results(test, pass, note) values ('Two notes cannot have the same name', ok, '');

  -- ================= USERS =================
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub,  'authenticated', 'authenticated', 'test-b@fitassist.test',
       '{"first_name":"TEST","last_name":"B"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;
  insert into public.user_allergies (user_id, allergen) values (ua, 'eggs');
  insert into public.user_allergies (user_id, other_name) values (ua, 'TEST allergy') returning id into allergy;
  insert into public.user_avoided_foods (user_allergy_id, user_id, food_id)
    values (allergy, ua, (select id from public.foods where fct_id = 'A020'));

  -- ================= SEARCH (as TEST A) =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  select string_agg(s.name, ', ') into msg
  from public.search_rag_documents('How can I hit my protein today?') s where s.name like 'test-%';
  insert into test_results(test, pass, note) values ('"protein" finds the protein note first; a switched-off note is never found',
    msg like 'test-protein%' and msg not like '%test-off%', coalesce(msg, 'none'));

  select string_agg(s.name, ', ') into msg
  from public.search_rag_documents('Ilang karne ang kailangan ko?') s where s.name like 'test-%';
  insert into test_results(test, pass, note) values ('A Tagalog word in a note is found ("karne")',
    msg = 'test-protein', coalesce(msg, 'none'));

  select count(*) into n from public.search_rag_documents('what is the weather like?') s where s.name like 'test-%';
  insert into test_results(test, pass, note) values ('A question with no shared words finds no TEST note', n = 0, n || ' found');

  select count(*) into n from public.search_rag_documents('how can i should what the');
  insert into test_results(test, pass, note) values ('Only common words: nothing found, no error', n = 0, n || ' found');

  select count(*) into n from public.search_rag_documents(repeat('protein rest calories ', 100));
  insert into test_results(test, pass, note) values ('At most 3 notes are returned', n <= 3, n || ' returned');

  select count(*) into n from public.rag_documents where name like 'test-%';
  insert into test_results(test, pass, note) values ('Signed-in users can read the notes (like foods)', n = 4, n || ' seen');

  begin
    insert into public.rag_documents (name, title, body, source) values ('test-user', 'x', 'x', 'x');
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  update public.rag_documents set body = 'HACKED' where name = 'test-protein';
  delete from public.rag_documents where name = 'test-rest';
  execute 'reset role';
  select count(*) into n from public.rag_documents where name in ('test-protein', 'test-rest') and body <> 'HACKED';
  insert into test_results(test, pass, note) values ('A user cannot add, change or delete notes', ok and n = 2, n || ' of 2 unchanged');

  -- ================= ADMIN =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.rag_documents (name, title, body, source) values ('test-admin', 'TEST Admin note', 'Sleep helps recovery.', 'TEST');
  update public.rag_documents set body = 'Daily protein (meat, fish, karne, isda) = body weight x 1.6 g.' where name = 'test-protein';
  update public.rag_documents set active = false where name = 'test-rest';
  execute 'reset role';
  select count(*) into n from public.rag_documents
  where (name = 'test-admin') or (name = 'test-protein' and body like '%isda%') or (name = 'test-rest' and not active);
  insert into test_results(test, pass, note) values ('The admin can add, edit and switch off notes', n = 3, n || ' of 3');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select string_agg(s.name, ', ') into msg from public.search_rag_documents('isda o karne?') s where s.name like 'test-%';
  select count(*) into n from public.search_rag_documents('pahinga') s where s.name = 'test-rest';
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An edited note is used at once; a switched-off note is not',
    msg = 'test-protein' and n = 0, coalesce(msg, 'none') || ' / rest found ' || n);

  -- ================= QUESTION COUNTER =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.coach_count_question();
  perform public.coach_count_question();
  select public.coach_count_question() into n;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Each question adds 1 to today''s count', n = 3, n || ' questions');

  select count(*) into n from public.coach_usage where user_id = ua and usage_date = public.ph_today();
  insert into test_results(test, pass, note) values ('One row per user per Philippine day', n = 1, n || ' rows');

  select count(*) into n from information_schema.columns where table_schema = 'public' and table_name = 'coach_usage';
  insert into test_results(test, pass, note) values ('The counter keeps only user, date and count (no question text)', n = 3, n || ' columns');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    update public.coach_usage set questions = 0 where user_id = ua;
    get diagnostics n = row_count;
    ok := n = 0;
  exception when insufficient_privilege then ok := true;
  end;
  begin
    insert into public.coach_usage (user_id, usage_date, questions) values (ua, public.ph_today() + 1, 0);
    ok := false;
  exception when insufficient_privilege then null;
  end;
  execute 'reset role';
  select questions into n from public.coach_usage where user_id = ua and usage_date = public.ph_today();
  insert into test_results(test, pass, note) values ('A user cannot reset or change their own count', ok and n = 3, n || ' questions');

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.coach_usage where user_id = ua;
  select public.coach_count_question() into m;   -- TEST B's own first question
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user cannot see TEST A''s count; each user has their own',
    n = 0 and m = 1, n || ' rows seen, TEST B count ' || m);

  -- ================= FNRI FOODS =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  select string_agg(f.fct_id, ', ') into msg from public.coach_foods_in_question('Ilang cups ng rice ang pwede ko?') f;
  insert into test_results(test, pass, note) values ('"rice" finds white rice A020 (with its cup value) first',
    msg like 'A020%', coalesce(msg, 'none'));

  select count(*) into n from public.coach_foods_in_question('How can I hit my protein for fat loss?') f;
  insert into test_results(test, pass, note) values ('Nutrient words ("protein", "fat") are not taken as food names', n = 0, n || ' foods');

  select count(*) into n from public.coach_foods_in_question(repeat('rice fish egg milk bread chicken pork ', 20)) f;
  insert into test_results(test, pass, note) values ('At most 6 foods are returned', n <= 6, n || ' foods');

  select string_agg(f.fct_id, ', ') into msg from public.coach_foods_in_question('Can I eat leche flan?') f;
  select bool_or('eggs' = any(f.contains_allergens)) into ok from public.coach_foods_in_question('Can I eat leche flan?') f;
  insert into test_results(test, pass, note) values ('A food''s allergen tags come with it (leche flan: contains eggs)',
    coalesce(ok, false), coalesce(msg, 'none'));

  select count(*) into n from public.coach_top_foods('protein', 300);
  select bool_and(f.energy_kcal <= 300) into ok from public.coach_top_foods('protein', 300) f;
  insert into test_results(test, pass, note) values ('Top protein foods: 5, each 100 g within the calories left', n = 5 and ok, n || ' foods');

  select count(*) into n from public.coach_top_foods('protein', null) f
  where exists (select 1 from public.food_allergens a where a.food_id = f.id and a.allergen = 'eggs');
  insert into test_results(test, pass, note) values ('Top foods leave out the user''s allergy (eggs, contains or may contain)', n = 0, n || ' with eggs');

  select count(*) into n from public.coach_top_foods('carbs', null) f where f.fct_id = 'A020';
  select n + count(*) into n from public.coach_top_foods('carbs', 200) f where f.fct_id = 'A020';
  insert into test_results(test, pass, note) values ('Top foods leave out the user''s foods to avoid', n = 0, n || ' found');

  select (select max(protein_g) from public.coach_top_foods('protein', 400)) >= (select min(protein_g) from public.coach_top_foods('protein', 400))
     and (select protein_g from public.coach_top_foods('protein', 400) limit 1) = (select max(protein_g) from public.coach_top_foods('protein', 400))
    into ok;
  insert into test_results(test, pass, note) values ('Top foods are ordered by the nutrient, most first', ok, '');

  select count(*) into n from public.coach_top_foods('sugar', null);
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Only protein, carbs or fat can be asked for', n = 0, n || ' foods');

  -- ================= CLEAN UP =================
  delete from auth.users where id = ua;
  select count(*) into n from public.coach_usage where user_id = ua;
  insert into test_results(test, pass, note) values ('Deleting an account removes its count', n = 0, n || ' rows left');

  delete from auth.users where id in (ub, adm);
  delete from public.rag_documents where name like 'test-%';
  update public.rag_documents set active = true where name = any(real_on);
  select count(*) into n from public.rag_documents where name like 'test-%';
  select n + count(*) into n from auth.users where email like 'test-%@fitassist.test';
  insert into test_results(test, pass, note) values ('TEST notes and pretend users cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
