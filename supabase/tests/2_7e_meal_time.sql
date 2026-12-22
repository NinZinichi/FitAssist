-- Step 2.7e checks, meal and time eaten on food logs: a meal is required on new logs (one of 4),
-- the time starts at now and keeps minutes only, no later time than now on today's date, any time
-- on an earlier day, meal and time can be edited, a meal cannot be taken away, old logs have a time.
-- Creates a pretend user, checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_7e_meal_time.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
-- The Dashboard's meals total (3.7) never goes down, so it is put back at the end of this check.
create temp table if not exists meals_before (n bigint);
truncate meals_before;
insert into meals_before select meals_logged from public.app_totals for update;
grant insert on test_results to authenticated;
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua    uuid := gen_random_uuid();
  a001  bigint;
  today date := public.ph_today();
  now_ph timestamp := now() at time zone 'Asia/Manila';
  fl    bigint;
  n     int;
  ok    boolean;
  msg   text;
  t     time;
  m     text;
begin
  select id into a001 from public.foods where fct_id = 'A001';

  select count(*) into n from public.food_logs where eaten_time is null;
  insert into test_results(test, pass, note) values ('Every food log has a time eaten (old logs: the time they were logged)',
    n = 0, n || ' without a time');

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test',
          '{"first_name":"TEST","last_name":"A"}', now(), now());
  update public.profiles set created_at = now() - interval '3 days' where id = ua;

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  -- A meal is required, and only the 4 meals are allowed.
  begin
    insert into public.food_logs (food_id, grams) values (a001, 100);
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm like 'Pick a meal%'; msg := sqlerrm;
  end;
  insert into test_results(test, pass, note) values ('A new log needs a meal', ok, msg);

  begin
    insert into public.food_logs (meal, food_id, grams) values ('brunch', a001, 100);
    ok := false;
  exception when check_violation then ok := true;
  end;
  insert into test_results(test, pass, note) values ('Only breakfast, lunch, dinner or snack', ok, '');

  -- Time not sent: now (Philippine time), minutes only.
  insert into public.food_logs (meal, food_id, grams) values ('breakfast', a001, 100) returning id, eaten_time into fl, t;
  insert into test_results(test, pass, note) values ('Time not sent: the current Philippine time, no seconds',
    t = date_trunc('minute', now_ph)::time(0) or t = date_trunc('minute', now_ph + interval '1 minute')::time(0),
    t::text || ' (now ' || to_char(now_ph, 'HH24:MI:SS') || ')');

  -- Seconds are dropped; any time is fine on an earlier day.
  insert into public.food_logs (meal, food_id, grams, logged_date, eaten_time)
  values ('dinner', a001, 100, today - 1, '23:59:42') returning eaten_time into t;
  insert into test_results(test, pass, note) values ('Yesterday at 11:59 pm is fine; seconds are dropped',
    t = '23:59', t::text);

  -- No later time than now on today's date (skipped in the last hour before midnight).
  if now_ph::time < '22:58' then
    begin
      insert into public.food_logs (meal, food_id, grams, eaten_time)
      values ('snack', a001, 100, (now_ph + interval '1 hour')::time);
      ok := false; msg := 'saved';
    exception when others then ok := sqlerrm = 'Cannot log food for a later time'; msg := sqlerrm;
    end;
  else
    ok := true; msg := 'skipped near midnight';
  end if;
  insert into test_results(test, pass, note) values ('Today: a time later than now is refused', ok, msg);

  -- Edit meal and time.
  update public.food_logs set meal = 'lunch', eaten_time = '00:00' where id = fl;   -- midnight: never later than now (was 7:30, which failed before 7:30 am)
  select meal, eaten_time into m, t from public.food_logs where id = fl;
  insert into test_results(test, pass, note) values ('Meal and time can be edited (lunch, 12:00 am)',
    m = 'lunch' and t = '00:00', m || ' ' || t::text);

  if now_ph::time < '22:58' then
    begin
      update public.food_logs set eaten_time = (now_ph + interval '1 hour')::time where id = fl;
      ok := false; msg := 'saved';
    exception when others then ok := sqlerrm = 'Cannot log food for a later time'; msg := sqlerrm;
    end;
  else
    ok := true; msg := 'skipped near midnight';
  end if;
  insert into test_results(test, pass, note) values ('An edit cannot move the time past now today', ok, msg);

  begin
    update public.food_logs set meal = null where id = fl;
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm like 'Pick a meal%'; msg := sqlerrm;
  end;
  insert into test_results(test, pass, note) values ('A meal cannot be taken away', ok, msg);

  -- Editing only the grams keeps the meal and time.
  update public.food_logs set grams = 150 where id = fl;
  select meal, eaten_time into m, t from public.food_logs where id = fl;
  insert into test_results(test, pass, note) values ('Editing the grams keeps the meal and time',
    m = 'lunch' and t = '00:00', m || ' ' || t::text);

  execute 'reset role';

  -- ---------- clean up ----------
  delete from auth.users where id = ua;
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.food_logs where user_id = ua) into n;
  insert into test_results(test, pass, note) values ('Pretend user and their logs cleaned up', n = 0, n || ' left');
end;
$$;

update public.app_totals set meals_logged = (select n from meals_before) where id;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
