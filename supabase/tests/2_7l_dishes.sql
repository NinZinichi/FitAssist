-- Step 2.7l checks, recommended meals (dishes) and logging a dish:
--   a dish's values / allergens (worked out from the FNRI ingredients),
--   the allergy filter (each listed allergy, May contain too, and "Others" foods to avoid),
--   a dish log (servings x serving grams, snapshot kept when the recipe changes or the dish is deleted),
--   the "food or dish" rules, users cannot change dishes, the admin can, a food in a dish cannot be deleted.
-- Creates a pretend user, a pretend admin, a TEST food and TEST dishes; deletes them all at the end.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_7l_dishes.sql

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
  ua     uuid := gen_random_uuid();
  adm    uuid := gen_random_uuid();
  a001   bigint;
  f018   bigint;
  tfood  bigint;
  tdish  bigint;
  arroz  bigint;
  dulong bigint;
  fl     bigint;
  allergy bigint;
  n      int;
  ok     boolean;
  msg    text;
  r      record;
  g      numeric;
  k      numeric;
  nm     text;
  expect int;
  before int;   -- dishes before this check
begin
  select id into a001 from public.foods where fct_id = 'A001';
  select id into f018 from public.foods where fct_id = 'F018';
  select count(*) into before from public.dishes;

  -- ---------- five TEST dishes, each one FNRI food at 100 g (since 3.4 an admin can change the starting meals) ----------
  insert into public.dishes (name, alt_name)
    select 'TEST ' || c, 'TEST ' || c from unnest(array['R011', 'R097', 'R012', 'R031', 'R005']) c;
  insert into public.dish_ingredients (dish_id, food_id, grams)
    select d.id, f.id, 100 from public.dishes d join public.foods f on d.name = 'TEST ' || f.fct_id;
  select id into arroz  from public.dishes where name = 'TEST R011';
  select id into dulong from public.dishes where name = 'TEST R097';

  select count(*) into n
  from public.dishes d
  cross join lateral public.dish_values(d.id) v
  join public.foods f on d.name = 'TEST ' || f.fct_id
  where v.serving_grams = 100 and v.kcal_per_100 = f.energy_kcal and v.protein_per_100 = f.protein_g
    and v.fat_per_100 = f.fat_g and v.carbs_per_100 = f.carbs_g;
  insert into test_results(test, pass, note) values ('A dish of one food at 100 g has the food''s own values', n = 5, n || ' of 5');

  insert into test_results(test, pass, note) values ('R097 (dulong omelet) contains Seafood and Eggs',
    public.dish_allergen_codes(dulong, 'contains') = array['seafood', 'eggs'],
    public.dish_allergen_codes(dulong, 'contains')::text);
  insert into test_results(test, pass, note) values ('R031 (kare-kare): May contain Peanuts',
    public.dish_allergen_codes((select id from public.dishes where name = 'TEST R031'), 'may_contain') = array['peanuts'], '');
  insert into test_results(test, pass, note) values ('R011 (arroz caldo) has no allergens',
    public.dish_allergen_codes(arroz, 'contains') = '{}' and public.dish_allergen_codes(arroz, 'may_contain') = '{}', '');

  -- ---------- pretend user and admin ----------
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;
  update public.profiles set created_at = now() - interval '3 days' where id = ua;

  -- ---------- the allergy filter ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.recommended_dishes();
  insert into test_results(test, pass, note) values ('No allergies: every dish is recommended', n = before + 5, n || ' dishes');

  -- one listed allergy at a time: the dishes with it (Contains or May contain) are left out
  for r in select * from (values
      ('seafood',    'TEST R097'),
      ('eggs',       'TEST R097'),
      ('dairy',      'TEST R012'),
      ('peanuts',    'TEST R031'),       -- May contain is left out too
      ('soy_gluten', 'TEST R005')) v(code, gone)
  loop
    insert into public.user_allergies (user_id, allergen) values (ua, r.code);
    select count(*), count(*) filter (where rd.name = r.gone) into n, expect from public.recommended_dishes() rd;
    insert into test_results(test, pass, note) values ('Allergy ' || r.code || ': ' || r.gone || ' and every other dish with it left out',
      expect = 0 and n = (select count(*) from public.dishes d where not exists (
        select 1 from public.dish_ingredients i left join public.food_allergens a on a.food_id = i.food_id
        where i.dish_id = d.id and (a.allergen = r.code or r.code = any (i.own_contains || i.own_may_contain)))), n || ' shown');
    delete from public.user_allergies where user_id = ua and allergen = r.code;
  end loop;

  -- an "Others" allergy with a food to avoid leaves out the dishes with that food
  insert into public.user_allergies (user_id, other_name) values (ua, 'TEST allergy') returning id into allergy;
  insert into public.user_avoided_foods (user_allergy_id, user_id, food_id)
    values (allergy, ua, (select id from public.foods where fct_id = 'R011'));
  select count(*), count(*) filter (where rd.id = arroz) into n, expect from public.recommended_dishes() rd;
  insert into test_results(test, pass, note) values ('Food to avoid (R011): its dish left out', n < before + 5 and expect = 0, n || ' shown');
  delete from public.user_allergies where id = allergy;
  execute 'reset role';

  -- ---------- users cannot change dishes; the admin can ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  ok := true;
  begin
    insert into public.dishes (name) values ('TEST hacked dish');
    ok := false;
  exception when insufficient_privilege then null;
  end;
  update public.dishes set name = 'HACKED' where id = arroz;
  get diagnostics n = row_count;
  if n > 0 then ok := false; end if;
  update public.dish_ingredients set grams = 1 where dish_id = arroz;
  get diagnostics n = row_count;
  if n > 0 then ok := false; end if;
  delete from public.dish_ingredients where dish_id = arroz;
  get diagnostics n = row_count;
  if n > 0 then ok := false; end if;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A user can read dishes but not add, change or delete them',
    ok and (select name from public.dishes where id = arroz) = 'TEST R011'
       and (select grams from public.dish_ingredients where dish_id = arroz) = 100, '');

  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g)
    values ('TEST food', 'T', 100, 10, 5, 0) returning id into tfood;
  insert into public.dishes (name, alt_name) values ('TEST dish', 'TEST ulam') returning id into tdish;
  -- A001 50 g + TEST food 150 g: per 100 g of dish = (A001 kcal x 50 + 100 x 150) / 200
  insert into public.dish_ingredients (dish_id, food_id, grams) values (tdish, a001, 50), (tdish, tfood, 150);
  execute 'reset role';
  select v.serving_grams, v.kcal_per_100 into g, k from public.dish_values(tdish) v;
  insert into test_results(test, pass, note) values ('The admin can add a dish; its values are the ingredients added up per 100 g',
    g = 200 and k = ((select energy_kcal from public.foods where id = a001) * 50 + 100 * 150) / 200,
    g || ' g, ' || round(k, 2) || ' kcal / 100 g');
  select v.fiber_per_100 into k from public.dish_values(tdish) v;
  insert into test_results(test, pass, note) values ('A missing value in an ingredient (fiber) stays empty for the dish, not 0',
    k is null, coalesce(k::text, 'empty'));

  -- ---------- logging a dish ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.food_logs (meal, dish_id, servings) values ('lunch', tdish, 1.5)
    returning id, grams, energy_kcal, food_alt_name into fl, g, k, nm;
  insert into test_results(test, pass, note) values ('Logging 1.5 servings saves 300 g, the dish''s name and kcal',
    g = 300 and nm = 'TEST ulam' and k = ((select energy_kcal from public.foods where id = a001) * 50 + 100 * 150) / 200 * 3,
    g || ' g, ' || round(k, 1) || ' kcal, ' || nm);

  update public.food_logs set servings = 0.5 where id = fl returning grams into g;
  insert into test_results(test, pass, note) values ('Editing to 0.5 servings: 100 g', g = 100, g || ' g');

  update public.food_logs set grams = 999 where id = fl returning grams into g;
  insert into test_results(test, pass, note) values ('Typing grams on a dish log is ignored (servings decide)', g = 100, g || ' g');

  for r in select * from (values
      ('both', 'Log a food or a dish, not both'),
      ('neither', 'Pick a food to log'),
      ('cups', 'A dish is logged in servings, not cups'),
      ('no servings', 'Enter how many servings'),
      ('food servings', 'Servings are only for dishes; enter grams')) v(c, err)
  loop
    begin
      if r.c = 'both' then
        insert into public.food_logs (meal, food_id, dish_id, grams, servings) values ('lunch', a001, tdish, 100, 1);
      elsif r.c = 'neither' then
        insert into public.food_logs (meal, grams) values ('lunch', 100);
      elsif r.c = 'cups' then
        insert into public.food_logs (meal, dish_id, servings, cups) values ('lunch', tdish, 1, 1);
      elsif r.c = 'no servings' then
        insert into public.food_logs (meal, dish_id, grams) values ('lunch', tdish, 100);
      else
        insert into public.food_logs (meal, food_id, grams, servings) values ('lunch', a001, 100, 1);
      end if;
      ok := false; msg := 'saved';
    exception when others then ok := sqlerrm = r.err; msg := sqlerrm;
    end;
    insert into test_results(test, pass, note) values ('Refused: ' || r.c, ok, msg);
  end loop;

  ok := true;
  foreach g in array array[0, 0.3, 10.5, 11]::numeric[] loop
    begin
      insert into public.food_logs (meal, dish_id, servings) values ('lunch', tdish, g);
      ok := false;
    exception when check_violation then null;
    end;
  end loop;
  insert into test_results(test, pass, note) values ('Servings only 0.5 to 10, in halves (0, 0.3, 10.5, 11 refused)', ok, '');

  begin
    update public.food_logs set dish_id = arroz where id = fl;
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  insert into test_results(test, pass, note) values ('An edit cannot change which dish was eaten', ok, '');
  execute 'reset role';

  -- ---------- snapshot: recipe changes and deleting the dish keep the log ----------
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.dish_ingredients set grams = 500 where dish_id = tdish and food_id = tfood;
  execute 'reset role';
  select grams, energy_kcal into g, k from public.food_logs where id = fl;
  insert into test_results(test, pass, note) values ('Changing the recipe later does not change a saved log',
    g = 100 and k = ((select energy_kcal from public.foods where id = a001) * 50 + 100 * 150) / 200,
    g || ' g, ' || round(k, 1) || ' kcal');

  -- a food used in a dish cannot be deleted
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    delete from public.foods where id = tfood;
    ok := false;
  exception when foreign_key_violation then ok := true;
  end;
  insert into test_results(test, pass, note) values ('A food used in a dish cannot be deleted', ok, '');

  delete from public.dishes where id = tdish;
  execute 'reset role';
  select dish_id is null and food_alt_name = 'TEST ulam' and grams = 100, energy_kcal into ok, k
  from public.food_logs where id = fl;
  insert into test_results(test, pass, note) values ('Deleting the dish keeps the log (name, grams, kcal)', ok, round(k, 1) || ' kcal');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.food_logs set servings = 1 where id = fl returning grams into g;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A log of a deleted dish can still be edited (1 serving = its saved 200 g)',
    g = 200, g || ' g');

  -- ---------- clean up ----------
  delete from public.dishes where name like 'TEST R0%';
  delete from public.foods where id = tfood;
  delete from auth.users where id in (ua, adm);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.food_logs where user_id = ua)
       + (select count(*) from public.dishes where name like 'TEST%')
       + (select count(*) from public.foods where name like 'TEST%')
       + (select count(*) from public.dishes) - before into n;
  insert into test_results(test, pass, note) values ('Pretend users, TEST food and TEST dish cleaned up; the dishes are as before', n = 0, n || ' extra');
end;
$$;

update public.app_totals set meals_logged = (select n from meals_before) where id;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
