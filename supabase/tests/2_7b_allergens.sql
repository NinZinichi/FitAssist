-- Step 2.7c checks, allergen tags (food_allergens): the accepted list is saved, the 2 left-out
-- tags are not there, search and recent foods return the tags in list order, users can only read
-- them, an admin can change them, and a deleted food's tags go with it.
-- Creates pretend users (and one TEST food), checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_7b_allergens.sql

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
  adm   uuid := gen_random_uuid();
  a020  bigint;
  m016  bigint;
  tfood bigint;
  n     int;
  ok    boolean;
  msg   text;
  c     text[];
  mc    text[];
begin
  select id into a020 from public.foods where fct_id = 'A020';
  select id into m016 from public.foods where fct_id = 'M016';

  -- ================= THE SAVED LIST =================
  select count(*) into n from public.food_allergens;
  insert into test_results(test, pass, note) values ('The accepted list is saved: 701 tags', n = 701, n || ' tags');

  select count(*) into n from public.food_allergens a join public.foods f on f.id = a.food_id
  where (f.fct_id = 'J018' and a.allergen = 'dairy') or (f.fct_id = 'H001' and a.allergen = 'eggs');
  insert into test_results(test, pass, note) values ('Left out: breast milk as dairy, ant eggs as eggs', n = 0, n || ' found');

  select string_agg(a.allergen || ':' || a.certainty, ', ' order by a.allergen) into msg
  from public.food_allergens a where a.food_id = m016;
  insert into test_results(test, pass, note) values ('Leche flan (M016): contains dairy and eggs',
    msg = 'dairy:contains, eggs:contains', coalesce(msg, 'none'));

  select string_agg(a.allergen || ':' || a.certainty, ', ' order by a.allergen) into msg
  from public.food_allergens a join public.foods f on f.id = a.food_id where f.fct_id = 'A045';
  insert into test_results(test, pass, note) values ('Ensaymada (A045): may contain dairy and eggs, contains soy / gluten',
    msg = 'dairy:may_contain, eggs:may_contain, soy_gluten:contains', coalesce(msg, 'none'));

  select count(*) into n from public.food_allergens where food_id = a020;
  insert into test_results(test, pass, note) values ('Plain boiled rice (A020) has no tags', n = 0, n || ' tags');

  begin
    insert into public.food_allergens (food_id, allergen, certainty) values (a020, 'eggs', 'maybe');
    ok := false;
  exception when check_violation then ok := true;
  end;
  insert into test_results(test, pass, note) values ('Only "contains" or "may_contain" can be saved', ok, '');

  -- ================= SEARCH AND RECENT FOODS =================
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"Admin"}', now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;
  update public.profiles set created_at = now() - interval '3 days' where id = ua;

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  select s.contains_allergens, s.may_contain_allergens into c, mc
  from public.search_foods('creme custard') s where s.fct_id = 'M016';
  insert into test_results(test, pass, note) values ('Search returns the tags in list order (eggs before dairy)',
    c = array['eggs', 'dairy'] and mc = '{}', coalesce(c::text, 'none') || ' / ' || coalesce(mc::text, 'none'));

  select s.contains_allergens, s.may_contain_allergens into c, mc
  from public.search_foods('rice boiled well') s;
  insert into test_results(test, pass, note) values ('A food with no tags returns empty lists (not missing)',
    c = '{}' and mc = '{}', coalesce(c::text, 'null') || ' / ' || coalesce(mc::text, 'null'));

  insert into public.food_logs (meal, user_id, food_id, logged_date, grams) values ('lunch', ua, m016, public.ph_today(), 100);
  select r.contains_allergens into c from public.recent_foods() r where r.id = m016;
  insert into test_results(test, pass, note) values ('Recent foods return the tags too', c = array['eggs', 'dairy'],
    coalesce(c::text, 'none'));

  -- ================= WHO CAN CHANGE TAGS =================
  select count(*) into n from public.food_allergens;
  insert into test_results(test, pass, note) values ('A signed-in user can read every tag', n = 701, n || ' seen');

  begin
    insert into public.food_allergens (food_id, allergen, certainty) values (a020, 'eggs', 'contains');
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  insert into test_results(test, pass, note) values ('A user cannot add a tag', ok, '');

  update public.food_allergens set certainty = 'may_contain' where food_id = m016;
  delete from public.food_allergens where food_id = m016;
  execute 'reset role';
  select count(*) into n from public.food_allergens where food_id = m016 and certainty = 'contains';
  insert into test_results(test, pass, note) values ('A user cannot change or remove tags', n = 2, n || ' of 2 untouched');

  -- Someone not signed in cannot read tags.
  execute 'set local role anon';
  begin
    select count(*) into n from public.food_allergens;
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in cannot read tags', ok, '');

  -- An admin can add, change and remove tags (later from the web admin).
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.food_allergens (food_id, allergen, certainty) values (a020, 'peanuts', 'may_contain');
  update public.food_allergens set certainty = 'contains' where food_id = a020 and allergen = 'peanuts';
  select certainty into msg from public.food_allergens where food_id = a020 and allergen = 'peanuts';
  delete from public.food_allergens where food_id = a020 and allergen = 'peanuts';
  select count(*) into n from public.food_allergens where food_id = a020;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An admin can add, change and remove a tag',
    msg = 'contains' and n = 0, coalesce(msg, 'not added') || ', ' || n || ' left');

  -- A deleted food takes its tags with it.
  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g)
  values ('TEST food with tags', 'T', 100, 1, 1, 1) returning id into tfood;
  insert into public.food_allergens (food_id, allergen, certainty) values (tfood, 'eggs', 'contains');
  delete from public.foods where id = tfood;
  select count(*) into n from public.food_allergens where food_id = tfood;
  insert into test_results(test, pass, note) values ('Deleting a food removes its tags', n = 0, n || ' left');

  -- ---------- clean up ----------
  delete from auth.users where id in (ua, adm);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.food_logs where user_id in (ua, adm))
       + (select count(*) from public.foods where name = 'TEST food with tags')
       + (select count(*) - 701 from public.food_allergens) into n;
  insert into test_results(test, pass, note) values ('Pretend users, their log and the TEST food cleaned up; still 701 tags',
    n = 0, n || ' left');
end;
$$;

update public.app_totals set meals_logged = (select n from meals_before) where id;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
