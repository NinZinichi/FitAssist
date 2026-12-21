-- Step 2.9b checks, the coach's chat history: 3 chats per user, the oldest leaves when a 4th is
-- added, a continued chat becomes the newest, and only the owner can read or delete a chat.
-- Creates pretend users, checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_9b_coach_chats.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
grant insert on test_results to authenticated;
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua  uuid := gen_random_uuid();
  ub  uuid := gen_random_uuid();
  adm uuid := gen_random_uuid();
  c1 bigint; c2 bigint; c3 bigint; c4 bigint; c5 bigint; cb bigint;
  n int; m int; ok boolean; msg text;
begin
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub,  'authenticated', 'authenticated', 'test-b@fitassist.test',
       '{"first_name":"TEST","last_name":"B"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  -- ---------- TEST B has a chat of their own ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  cb := public.coach_save_exchange(null, 'TEST B chat', 'TEST q', 'TEST a');
  execute 'reset role';

  -- ---------- TEST A ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  c1 := public.coach_save_exchange(null, 'TEST one', 'TEST q1', 'TEST a1');
  c2 := public.coach_save_exchange(null, 'TEST two', 'TEST q2', 'TEST a2');
  c3 := public.coach_save_exchange(null, 'TEST three', 'TEST q3', 'TEST a3');
  select string_agg(title, ', ' order by last_message_at desc, id desc) into msg from public.coach_chats;
  insert into test_results(test, pass, note) values ('3 chats are kept, newest first', msg = 'TEST three, TEST two, TEST one', msg);

  c4 := public.coach_save_exchange(null, 'TEST four', 'TEST q4', 'TEST a4');
  select string_agg(title, ', ' order by last_message_at desc, id desc) into msg from public.coach_chats;
  insert into test_results(test, pass, note) values ('A 4th chat removes the oldest; the others move down',
    msg = 'TEST four, TEST three, TEST two', msg);
  execute 'reset role';
  select count(*) into n from public.coach_messages where chat_id = c1;
  insert into test_results(test, pass, note) values ('The removed chat''s messages are gone too', n = 0, n || ' left');

  execute 'set local role authenticated';
  c5 := public.coach_save_exchange(c2, 'ignored title', 'TEST q5', 'TEST a5');
  select string_agg(title, ', ' order by last_message_at desc, id desc) into msg from public.coach_chats;
  insert into test_results(test, pass, note) values ('Continuing the oldest chat makes it the newest and keeps its title',
    c5 = c2 and msg = 'TEST two, TEST four, TEST three', msg);
  select string_agg(role || ':' || body, ' | ' order by id) into msg from public.coach_messages where chat_id = c2;
  insert into test_results(test, pass, note) values ('Messages stay in order (question, answer, ...)',
    msg = 'user:TEST q2 | coach:TEST a2 | user:TEST q5 | coach:TEST a5', msg);

  c5 := public.coach_save_exchange(c1, 'TEST again', 'TEST q6', 'TEST a6');   -- c1 no longer exists
  select count(*) into n from public.coach_chats;
  insert into test_results(test, pass, note) values ('Continuing a removed chat starts a new one (still 3)', c5 <> c1 and n = 3, n || ' chats');

  c5 := public.coach_save_exchange(null, '   ', 'TEST q7', 'TEST a7');
  select title into msg from public.coach_chats where id = c5;
  insert into test_results(test, pass, note) values ('An empty title becomes "New chat"', msg = 'New chat', msg);
  c5 := public.coach_save_exchange(null, repeat('long ', 40), 'TEST q8', 'TEST a8');
  select char_length(title) into n from public.coach_chats where id = c5;
  insert into test_results(test, pass, note) values ('A long title is cut to 60 letters', n <= 60, n || ' letters');

  -- ---------- other people's chats ----------
  select count(*) into n from public.coach_chats where user_id = ub;
  select count(*) into m from public.coach_messages where user_id = ub;
  insert into test_results(test, pass, note) values ('Another user''s chats cannot be read', n + m = 0, n + m || ' rows seen');
  begin
    insert into public.coach_messages (chat_id, role, body) values (cb, 'user', 'TEST sneaky');
    ok := false;
  exception when foreign_key_violation then ok := true;
  end;
  insert into test_results(test, pass, note) values ('A message cannot be put in another user''s chat', ok, '');
  c5 := public.coach_save_exchange(cb, 'TEST mine', 'TEST q9', 'TEST a9');
  delete from public.coach_chats where id = cb;
  execute 'reset role';
  select count(*) into n from public.coach_messages where chat_id = cb;
  insert into test_results(test, pass, note) values ('Another user''s chat cannot be continued or deleted', c5 <> cb and n = 2, n || ' messages still there');

  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select (select count(*) from public.coach_chats) + (select count(*) from public.coach_messages) into n;
  delete from public.coach_chats where id = cb;
  execute 'reset role';
  select count(*) into m from public.coach_chats where id = cb;
  insert into test_results(test, pass, note) values ('Admins cannot read or delete users'' chats', n = 0 and m = 1, n || ' rows seen');

  -- ---------- delete ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select id into c5 from public.coach_chats limit 1;
  delete from public.coach_chats where id = c5;
  select count(*) into n from public.coach_chats;
  select count(*) into m from public.coach_messages where chat_id = c5;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A user can delete their own chat with its messages', n = 2 and m = 0, n || ' chats left');

  delete from auth.users where id = ua;
  select (select count(*) from public.coach_chats where user_id = ua) + (select count(*) from public.coach_messages where user_id = ua) into n;
  insert into test_results(test, pass, note) values ('Deleting an account removes its chats', n = 0, n || ' rows left');
  delete from auth.users where id in (ub, adm);
  select count(*) into n from auth.users where email like 'test-%@fitassist.test';
  insert into test_results(test, pass, note) values ('Pretend users cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
