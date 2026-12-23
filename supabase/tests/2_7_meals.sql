-- Step 2.7 checks, Meals: food search, recent foods, edits (amount and date only), no date before
-- the sign-up day, quarter cups, a deleted food's logs, missing values stay empty.
-- Creates pretend users (and one TEST food), checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_7_meals.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
-- The Dashboard's meals total (3.7) never goes down, so it is put back at the end of this check.
create temp table if not exists meals_before (n bigint);
truncate meals_before;
insert into meals_before select meals_logged from public.app_totals for update;
-- The checks below write results while acting as a pretend user too.
grant insert on test_results to authenticated;
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua    uuid := gen_random_uuid();
  ub    uuid := gen_random_uuid();
  today date := public.ph_today();
  a005  bigint;
  a020  bigint;
  nofib bigint;   -- a food with no fiber value
  tfood bigint;
  fl    bigint;
  fl2   bigint;
  n     int;
  m     int;
  ok    boolean;
  msg   text;
  t     record;
  first_name text;
  alt   text;
begin
  select id into a005 from public.foods where fct_id = 'A005';
  select id into a020 from public.foods where fct_id = 'A020';
  select id into nofib from public.foods where fiber_g is null and fct_id is not null order by fct_id limit 1;

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub, 'authenticated', 'authenticated', 'test-b@fitassist.test',
       '{"first_name":"TEST","last_name":"B"}', now(), now());
  -- TEST A signed up 3 days ago (Philippine date).
  update public.profiles set created_at = now() - interval '3 days' where id = ua;

  -- ================= SEARCH =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  select count(*), min(name) filter (where rn = 1), min(rn) filter (where fct_id = 'A020') into n, first_name, m
  from (select s.name, s.fct_id, row_number() over () as rn from public.search_foods('rice') s) x;
  insert into test_results(test, pass, note) values ('Search "rice": at most 30, plain boiled rice A020 first',
    n between 1 and 30 and m = 1,
    n || ' results, first: ' || coalesce(first_name, '-') || ', A020 at ' || coalesce(m::text, 'not listed'));

  select count(*), min(fct_id) into n, msg from public.search_foods('rice   boiled  well') s;
  insert into test_results(test, pass, note) values ('Search with several words: every word must match ("rice boiled well" = A020)',
    n = 1 and msg = 'A020', n || ' results, ' || coalesce(msg, '-'));

  -- Common foods first (t9_everyday_foods.sql); among the others, every name starting with the text
  -- comes before any that does not.
  select count(*) into n from (
    select s.name, s.alt_name, row_number() over () as rn,
           (s.name ilike 'chicken%' or coalesce(s.alt_name, '') ilike 'chicken%') as starts
    from public.search_foods('chicken') s join public.foods f on f.id = s.id and not f.is_common) a
  where not a.starts and exists (
    select 1 from (
      select s2.name, row_number() over () as rn,
             (s2.name ilike 'chicken%' or coalesce(s2.alt_name, '') ilike 'chicken%') as starts
      from public.search_foods('chicken') s2 join public.foods f on f.id = s2.id and not f.is_common) b
    where b.starts and b.rn > a.rn);
  insert into test_results(test, pass, note) values ('Search: after the common foods, names that start with the text come first', n = 0, n || ' out of order');

  select count(*) into n from public.search_foods('a');
  select count(*) into m from public.search_foods('  ');
  insert into test_results(test, pass, note) values ('Search needs at least 2 letters', n = 0 and m = 0, n || ' / ' || m);

  select count(*) into n from public.search_foods('%%');
  insert into test_results(test, pass, note) values ('Search: % is a plain letter, not "match anything"', n < 30, n || ' results');

  execute 'reset role';
  select f.alt_name, f.fct_id into alt, msg from public.foods f where f.alt_name is not null and f.show_to_users order by f.fct_id limit 1;
  execute 'set local role authenticated';
  select count(*) into n from public.search_foods(alt) s where s.fct_id = msg;
  insert into test_results(test, pass, note) values ('Search finds a food by its Filipino name', n >= 1, alt || ': ' || n);

  select * into t from public.search_foods('well-milled, boiled') s where s.fct_id = 'A020';
  insert into test_results(test, pass, note) values ('Search gives per-100 g values and the rice cup (A020: its usual portion)',
    t.cup_grams = (select portion_grams from public.foods where fct_id = 'A020'), coalesce(t.energy_kcal::text, '-') || ' kcal, cup ' || coalesce(t.cup_grams::text, '-'));
  execute 'reset role';

  insert into test_results(test, pass, note) values ('Someone not signed in cannot run search_foods or recent_foods',
    not has_function_privilege('anon', 'public.search_foods(text)', 'execute')
    and not has_function_privilege('anon', 'public.recent_foods()', 'execute'), 'ok');

  -- ================= RECENT FOODS =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.food_logs (meal, food_id, grams) values ('lunch', a005, 100);
  insert into public.food_logs (meal, food_id, cups) values ('lunch', a020, 1);
  execute 'reset role';
  -- created_at is not a column users may send; set the order by hand (as the owner).
  update public.food_logs set created_at = now() - interval '2 minutes' where user_id = ua and food_id = a020;
  update public.food_logs set created_at = now() - interval '1 minute' where user_id = ua and food_id = a005;
  execute 'set local role authenticated';
  select count(*), (array_agg(r.id))[1] into n, fl from public.recent_foods() r;
  insert into test_results(test, pass, note) values ('Recent foods: each food once, newest first (A005, then A020)',
    n = 2 and fl = a005, n || ' foods, first id ' || coalesce(fl::text, '-'));

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  select count(*) into n from public.recent_foods();
  insert into test_results(test, pass, note) values ('Recent foods: another user sees none of them', n = 0, n || ' foods');
  execute 'reset role';
  -- (TEST A's two logs stay for the checks below.)

  -- ================= EDITS =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select id into fl from public.food_logs where user_id = ua and food_id = a005;
  begin
    update public.food_logs set food_id = a020 where id = fl;
    ok := false; msg := 'was accepted';
  exception when insufficient_privilege then ok := true; msg := 'refused';
  end;
  insert into test_results(test, pass, note) values ('A log''s food cannot be changed (delete and log again)', ok, msg);

  update public.food_logs set grams = 250, logged_date = today - 1 where id = fl;
  select * into t from public.food_logs where id = fl;
  insert into test_results(test, pass, note) values ('Amount and date can be edited (A005 250 g, yesterday)',
    t.grams = 250 and t.logged_date = today - 1 and t.energy_kcal = t.kcal_per_100 * 2.5,
    t.grams || ' g on ' || t.logged_date || ', ' || round(t.energy_kcal, 1) || ' kcal');

  begin
    update public.food_logs set logged_date = today + 1 where id = fl;
    ok := false; msg := 'was accepted';
  exception when others then ok := sqlerrm = 'Cannot log food for a future date'; msg := sqlerrm;
  end;
  insert into test_results(test, pass, note) values ('An edit cannot move a log to a future date', ok, msg);

  insert into public.food_logs (meal, food_id, grams, logged_date) values ('lunch', a005, 100, today - 3) returning id into fl2;
  insert into test_results(test, pass, note) values ('A log on the sign-up day is accepted', fl2 is not null, 'ok');
  begin
    insert into public.food_logs (meal, food_id, grams, logged_date) values ('lunch', a005, 100, today - 4);
    ok := false; msg := 'was accepted';
  exception when others then ok := sqlerrm = 'Cannot log food before the day you signed up'; msg := sqlerrm;
  end;
  insert into test_results(test, pass, note) values ('No log before the sign-up day', ok, msg);
  begin
    update public.food_logs set logged_date = today - 10 where id = fl2;
    ok := false; msg := 'was accepted';
  exception when others then ok := sqlerrm = 'Cannot log food before the day you signed up'; msg := sqlerrm;
  end;
  insert into test_results(test, pass, note) values ('An edit cannot move a log before the sign-up day', ok, msg);
  delete from public.food_logs where id = fl2;

  -- ================= CUPS =================
  begin
    insert into public.food_logs (meal, food_id, cups) values ('lunch', a020, 0.3);
    ok := false; msg := 'was accepted';
  exception when check_violation then ok := true; msg := 'refused';
  end;
  insert into test_results(test, pass, note) values ('Cups go in quarter steps (0.3 cup refused)', ok, msg);

  insert into public.food_logs (meal, food_id, cups) values ('lunch', a020, 0.75) returning id into fl2;
  select * into t from public.food_logs where id = fl2;
  insert into test_results(test, pass, note) values ('¾ cup of A020 = 120 g = 155 kcal',
    t.grams = 120 and round(t.energy_kcal) = 155, t.grams || ' g, ' || round(t.energy_kcal, 2) || ' kcal');

  update public.food_logs set grams = 120, cups = null where id = fl2;
  select * into t from public.food_logs where id = fl2;
  insert into test_results(test, pass, note) values ('Switching a cup log to grams makes it a grams log',
    t.cups is null and t.grams = 120, coalesce(t.cups::text, 'no cups') || ', ' || t.grams || ' g');

  update public.food_logs set cups = 2 where id = fl2;
  select * into t from public.food_logs where id = fl2;
  insert into test_results(test, pass, note) values ('Switching a grams log of A020 back to cups works (2 cups = 320 g)',
    t.cups = 2 and t.grams = 320, t.cups || ' cups, ' || t.grams || ' g');
  delete from public.food_logs where id = fl2;

  -- ================= MISSING VALUES =================
  insert into public.food_logs (meal, food_id, grams) values ('lunch', nofib, 100) returning id into fl2;
  select * into t from public.food_logs where id = fl2;
  insert into test_results(test, pass, note) values ('A food with no fiber value: the log''s fiber stays empty, not 0',
    t.fiber_per_100 is null and t.fiber_g is null, coalesce(t.fiber_g::text, 'empty'));
  delete from public.food_logs where id = fl2;
  execute 'reset role';

  -- ================= DELETED FOOD =================
  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g)
  values ('TEST food to delete', 'T', 200, 10, 5, 20) returning id into tfood;
  execute 'set local role authenticated';
  insert into public.food_logs (meal, food_id, grams) values ('lunch', tfood, 50) returning id into fl2;
  execute 'reset role';
  delete from public.foods where id = tfood;
  execute 'set local role authenticated';
  update public.food_logs set grams = 150 where id = fl2;
  select * into t from public.food_logs where id = fl2;
  insert into test_results(test, pass, note) values ('Food deleted later: its log can still be edited from the copy (150 g = 300 kcal)',
    t.food_id is null and t.food_name = 'TEST food to delete' and t.energy_kcal = 300,
    coalesce(t.food_id::text, 'empty') || ', ' || t.energy_kcal || ' kcal');
  select count(*) into n from public.recent_foods() r where r.name = 'TEST food to delete';
  insert into test_results(test, pass, note) values ('A deleted food is not in recent foods', n = 0, n || ' found');
  delete from public.food_logs where id = fl2;
  select count(*) into n from public.food_logs where id = fl2;
  insert into test_results(test, pass, note) values ('Its log can still be deleted', n = 0, n || ' left');

  -- Another user cannot edit or delete TEST A's logs.
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  update public.food_logs set grams = 1 where user_id = ua;
  delete from public.food_logs where user_id = ua;
  execute 'reset role';
  select count(*) into n from public.food_logs where user_id = ua and grams <> 1;
  insert into test_results(test, pass, note) values ('Another user cannot edit or delete someone''s logs', n = 2, n || ' of 2 untouched');

  -- ---------- clean up ----------
  delete from auth.users where id in (ua, ub);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.food_logs where user_id in (ua, ub))
       + (select count(*) from public.foods where name = 'TEST food to delete') into n;
  insert into test_results(test, pass, note) values ('Pretend users, their logs and the TEST food cleaned up', n = 0, n || ' left');
end;
$$;

update public.app_totals set meals_logged = (select n from meals_before) where id;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
