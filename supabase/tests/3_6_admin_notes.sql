-- Step 3.6 checks, Web Admin RAG Documents page: list, search, the name tag made from the title, limits,
-- switching on/off, who added it, nothing overwritten, deleting, and what the coach finds after each change.
-- Creates pretend users and TEST notes, then deletes them. The real notes are not changed.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/3_6_admin_notes.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
grant insert on test_results to authenticated;   -- results are written while acting as them
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua uuid := gen_random_uuid();  adm uuid := gen_random_uuid();
  before text; t1 bigint; t2 bigint; t3 bigint; total_before int;
  n int; ok boolean; msg text; r record; what text;
begin
  select md5(string_agg(d::text, '|' order by d.id)), count(*) into before, total_before from public.rag_documents d;
  select count(*) into n from public.rag_documents where name like 'test-%';
  insert into test_results(test, pass, note) values ('No leftover TEST notes before starting', n = 0, n || ' found');

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  -- ================= A NORMAL USER =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  n := 0;
  begin perform public.admin_list_notes(); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_save_note(null, null, 'TEST x', 'x', 'x', true); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_delete_note(1); exception when insufficient_privilege then n := n + 1; end;
  insert into test_results(test, pass, note) values ('A normal user cannot use any of the three functions', n = 3, n || ' of 3 refused');

  -- ================= AS AN ADMIN =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  t1 := public.admin_save_note(null, null, '  TEST Piña   & Water!  ', E'\n Zqxwater helps.\n\nSecond line. \n', ' TEST ', true);
  select * into r from public.admin_list_notes(p_id => t1);
  insert into test_results(test, pass, note) values ('The name tag is made from the title', r.name = 'test-pina-water', r.name);
  insert into test_results(test, pass, note) values ('Spaces are trimmed; line breaks inside the note stay',
    r.title = 'TEST Piña & Water!' and r.body = E'Zqxwater helps.\n\nSecond line.' and r.source = 'TEST', r.title);
  insert into test_results(test, pass, note) values ('Added by the admin who is logged in', r.added_by_name = 'TEST ADMIN' and r.active, r.added_by_name);

  t2 := public.admin_save_note(null, null, 'test piña water', 'Zqxother.', 'TEST', false);
  t3 := public.admin_save_note(null, null, rpad('TEST ', 120, 'long '), 'Zqxlong.', 'TEST', true);
  select string_agg(d.name, ' ' order by d.id) into msg from public.rag_documents d where d.id in (t2, t3);
  insert into test_results(test, pass, note) values ('A taken tag gets a number; a long title gives a tag of at most 60',
    msg like 'test-pina-water-2 test-long-%' and (select char_length(d.name) <= 60 from public.rag_documents d where d.id = t3), msg);

  n := 0;
  foreach what in array array['title', 'empty title', 'long title', 'empty note', 'long note', 'empty source', 'long source'] loop
    begin
      perform public.admin_save_note(null, null,
        case what when 'title' then '!!! ???' when 'empty title' then ' ' when 'long title' then repeat('test', 31) else 'TEST limit' end,
        case what when 'empty note' then E' \n ' when 'long note' then repeat('x', 2001) else 'x' end,
        case what when 'empty source' then ' ' when 'long source' then repeat('x', 201) else 'x' end, true);
    exception when check_violation or raise_exception then n := n + 1;
    end;
  end loop;
  insert into test_results(test, pass, note) values ('Empty or too long title, note and source are refused', n = 7, n || ' of 7 refused');

  -- list, search, filter
  select max(x.total) into n from public.admin_list_notes(p_limit => 2) x;
  insert into test_results(test, pass, note) values ('The list counts every note, also the ones on other pages', n = total_before + 3, n || ' notes');
  select count(*) into n from public.admin_list_notes(p_search => 'zqxwater PIÑA') x where x.id = t1 and x.total = 1;
  insert into test_results(test, pass, note) values ('Search looks in the title and the note', n = 1, n || ' found');
  select string_agg(x.id::text, ',') into msg from public.admin_list_notes(p_search => 'test-pina', p_active => false) x;
  insert into test_results(test, pass, note) values ('Filter: off only, with the name tag searched', msg = t2::text, '');
  select count(*) filter (where x.added_by_name = 'admin') into n from public.admin_list_notes(p_limit => 50) x join public.rag_documents d on d.id = x.id and d.starting_note;
  insert into test_results(test, pass, note) values ('The starting notes say "Added by admin"',
    n = (select count(*) from public.rag_documents d where d.starting_note), n || ' notes');

  -- what the coach finds ("Try a question" uses the same search)
  select string_agg(s.name, ',') into msg from public.search_rag_documents('zqxwater zqxother') s;
  insert into test_results(test, pass, note) values ('Try a question: finds the note that is on, not the one that is off', msg = 'test-pina-water', coalesce(msg, 'none'));

  -- edit
  begin
    perform public.admin_save_note(t1, r.updated_at - interval '1 second', 'TEST overwrite', 'x', 'x', true); ok := false;
  exception when raise_exception then get stacked diagnostics msg = pg_exception_hint; ok := msg = 'changed';
  end;
  insert into test_results(test, pass, note) values ('Another admin''s change is not overwritten', ok, msg);
  perform public.admin_save_note(t1, r.updated_at, 'TEST New title', 'Zqxedited now.', 'TEST', true);
  update public.rag_documents set name = 'test-hacked', added_by = ua, starting_note = true where id = t1;
  select * into r from public.admin_list_notes(p_id => t1);
  insert into test_results(test, pass, note) values ('Name tag and "Added by" never change after saving',
    r.name = 'test-pina-water' and r.title = 'TEST New title' and r.added_by_name = 'TEST ADMIN', r.name);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  select (select string_agg(s.body, ',') from public.search_rag_documents('zqxedited') s) = 'Zqxedited now.'
     and not exists (select 1 from public.search_rag_documents('zqxwater')) into ok;
  insert into test_results(test, pass, note) values ('A user''s next question uses the edited note, not the old text', coalesce(ok, false), '');
  select count(*) into n from public.rag_documents d where d.id = t2;
  insert into test_results(test, pass, note) values ('A user cannot read a note that is off', n = 0, n || ' seen');

  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  perform public.admin_save_note(t1, r.updated_at, r.title, r.body, r.source, false);
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  select count(*) into n from public.search_rag_documents('zqxedited');
  insert into test_results(test, pass, note) values ('Switched off: the coach no longer finds it', n = 0, n || ' found');

  -- delete
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  perform public.admin_delete_note(t2);
  n := 0;
  begin perform public.admin_delete_note(t2); exception when no_data_found then n := n + 1; end;
  begin perform public.admin_save_note(t2, now(), 'TEST x', 'x', 'x', true); exception when no_data_found then n := n + 1; end;
  insert into test_results(test, pass, note) values ('A deleted note is gone: deleting or saving it again says so', n = 2, n || ' of 2');
  execute 'reset role';

  delete from auth.users where id = adm;
  select added_by is null into ok from public.rag_documents where id = t1;
  insert into test_results(test, pass, note) values ('Deleting an admin keeps their notes, without their name', coalesce(ok, false), '');

  -- the four notes without facts that get old
  select count(*) into n from public.rag_documents d
  where d.starting_note and (d.body like '%For now there are 8 meals%' or d.body like '%Goblet Squat%'
    or d.body like '%Superman Hold%' or d.body like '%Intermediate 2 (%');
  insert into test_results(test, pass, note) values ('No starting note names routines, exercises or the number of meals', n = 0, n || ' found');

  -- ================= CLEAN UP =================
  delete from public.rag_documents where id in (t1, t2, t3);
  delete from auth.users where id = ua;
  select md5(string_agg(d::text, '|' order by d.id)) into msg from public.rag_documents d;
  insert into test_results(test, pass, note) values ('TEST notes removed; the real notes are exactly as before', msg = before, '');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
