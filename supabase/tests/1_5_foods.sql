-- Step 1.5 checks: foods (FCT import) and foods to avoid for typed allergies.
-- Creates pretend users (and one TEST food), checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/1_5_foods.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua    uuid := gen_random_uuid();
  ub    uuid := gen_random_uuid();
  adm   uuid := gen_random_uuid();
  f1    bigint;   -- A001
  f2    bigint;   -- T012
  other bigint;   -- TEST A's typed allergy
  eggs  bigint;   -- TEST A's listed allergy
  tf    bigint;   -- TEST food made by the admin
  n     int;
  ok    boolean;
  msg   text;
  r     record;
  v     numeric;
begin
  select id into f1 from public.foods where fct_id = 'A001';
  select id into f2 from public.foods where fct_id = 'T012';

  -- ---------- imported data ----------
  select count(*) into n from public.foods where fct_id is not null;
  insert into test_results(test, pass, note) values ('The FCT foods are in (1,542 imported; an admin may delete some, step 3.3)', n between 1400 and 1542, n || ' foods');

  select count(*) into n from public.food_groups;
  select name into msg from public.food_groups where code = 'R';
  insert into test_results(test, pass, note) values ('17 food groups; R is spelled "Mixed Dishes"',
    n = 17 and msg = 'Combination Foods/Mixed Dishes', n || ' groups; R = ' || msg);

  select count(*) into n from public.foods where food_group = 'R';
  insert into test_results(test, pass, note) values ('The mixed dishes from group R are in (101 imported)', n >= 90, n || ' foods');

  select * into r from public.foods where id = f1;
  insert into test_results(test, pass, note) values ('A001 matches its file (per 100 g, total carbs), unless an admin edited it',
    r.fnri_edited or r.name = 'Corn grits, white' and r.alt_name = 'Mais, durog, puti' and r.food_group = 'A'
    and r.edible_portion_pct = 100 and r.energy_kcal = 357 and r.protein_g = 8.3 and r.fat_g = 1.5
    and r.carbs_g = 77.5 and r.fiber_g = 4.5 and r.sugars_g = 0.6 and r.sodium_mg = 1,
    r.energy_kcal || ' kcal, P ' || r.protein_g || ', F ' || r.fat_g || ', C ' || r.carbs_g
    || ', fiber ' || r.fiber_g || ', sugars ' || r.sugars_g || ', Na ' || r.sodium_mg);

  select * into r from public.foods where id = f2;
  insert into test_results(test, pass, note) values ('"-" in the file is saved empty, not 0 (T012 fiber, sugars, sodium)',
    r.fiber_g is null and r.sugars_g is null and r.sodium_mg is null,
    coalesce(r.fiber_g::text, 'empty') || ' / ' || coalesce(r.sugars_g::text, 'empty') || ' / ' || coalesce(r.sodium_mg::text, 'empty'));

  select alt_name into msg from public.foods where fct_id = 'R001';
  select count(*) into n from public.foods where alt_name in ('N/A', '-');
  insert into test_results(test, pass, note) values ('Filipino name "N/A" or "-" is saved empty',
    msg is null and n = 0, 'R001 = ' || coalesce(msg, 'empty') || '; ' || n || ' "N/A"/"-" left');

  select count(*) into n from public.foods where cup_grams is not null;
  select cup_grams into v from public.foods where fct_id = 'A020';
  insert into test_results(test, pass, note) values ('Only white rice (A020) has a cup weight: 200 kcal (155.04 g at 129 kcal)',
    n <= 1 and (v is null or v = (select round(20000 / energy_kcal, 2) from public.foods where fct_id = 'A020')), n || ' food(s), A020 = ' || coalesce(v::text, 'empty') || ' g');

  -- ---------- setup ----------
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub,  'authenticated', 'authenticated', 'test-b@fitassist.test',
       '{"first_name":"TEST","last_name":"B"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  -- ---------- acting as TEST A ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  select count(*) into n from public.foods;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User can read the food list', n = (select count(*) from public.foods), n || ' foods');
  execute 'set local role authenticated';

  begin
    insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g)
    values ('TEST food by user', 'T', 1, 1, 1, 1);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot add a food', ok, msg);
  execute 'set local role authenticated';

  update public.foods set energy_kcal = 1 where id = f1;
  get diagnostics n = row_count;
  delete from public.foods where id = f1;
  get diagnostics ok = row_count;   -- (reused) 0 rows -> false
  execute 'reset role';
  select energy_kcal into r from public.foods where id = f1;
  insert into test_results(test, pass, note) values ('User cannot change or delete a food',
    n = 0 and not ok and r.energy_kcal = 357, 'A001 still ' || r.energy_kcal || ' kcal');
  execute 'set local role authenticated';

  begin
    insert into public.user_allergies(user_id, other_name) values (ua, 'TEST Sesame') returning id into other;
    insert into public.user_allergies(user_id, allergen) values (ua, 'eggs') returning id into eggs;
    insert into public.user_avoided_foods(user_allergy_id, user_id, food_id) values (other, ua, f1), (other, ua, f2);
    ok := true; msg := 'saved 2 foods to avoid';
  exception when others then ok := false; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User can pick foods to avoid for a typed allergy', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.user_avoided_foods(user_allergy_id, user_id, food_id) values (eggs, ua, f1);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Foods to avoid cannot go on a listed allergy (eggs)', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.user_avoided_foods(user_allergy_id, user_id, food_id) values (other, ua, f1);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('The same food twice on one allergy is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    update public.user_allergies set other_name = null, allergen = 'dairy' where id = other;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A typed allergy with foods to avoid cannot become a listed one', ok, msg);

  -- ---------- acting as TEST B ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  select count(*) into n from public.user_avoided_foods where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user cannot see TEST A''s foods to avoid', n = 0, n || ' rows seen');
  execute 'set local role authenticated';

  begin
    insert into public.user_avoided_foods(user_allergy_id, user_id, food_id) values (other, ub, f1);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user cannot add foods to TEST A''s allergy (as self)', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.user_avoided_foods(user_allergy_id, user_id, food_id) values (other, ua, f1);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user cannot add foods to TEST A''s allergy (as TEST A)', ok, msg);
  execute 'set local role authenticated';

  delete from public.user_avoided_foods where user_id = ua;
  execute 'reset role';
  select count(*) into n from public.user_avoided_foods where user_id = ua;
  insert into test_results(test, pass, note) values ('Another user cannot delete TEST A''s foods to avoid', n = 2, n || ' still there');

  -- ---------- acting as TEST ADMIN ----------
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  select count(*) into n from public.user_avoided_foods where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Admin can see TEST A''s foods to avoid', n = 2, n || ' rows');
  execute 'set local role authenticated';

  begin
    insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g)
    values ('TEST food by admin', 'T', 100, 1, 1, 1) returning id into tf;
    update public.foods set energy_kcal = 120 where id = tf;
    select energy_kcal into r from public.foods where id = tf;
    delete from public.foods where id = tf;
    get diagnostics n = row_count;
    ok := r.energy_kcal = 120 and n = 1; msg := 'added, changed to ' || r.energy_kcal || ' kcal, deleted';
  exception when others then ok := false; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Admin can add, change and delete a food (no FCT id)', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g)
    values ('TEST negative', 'T', 100, -1, 1, 1);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A value below 0 is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.foods (fct_id, name, food_group, energy_kcal, protein_g, fat_g, carbs_g)
    values ('A001', 'TEST copy', 'A', 1, 1, 1, 1);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('The same FCT id twice is refused', ok, msg);

  -- ---------- not signed in ----------
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  begin
    select count(*) into n from public.foods;
    ok := (n = 0); msg := n || ' rows seen';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in cannot read foods', ok, msg);

  -- ---------- removing things ----------
  delete from public.user_allergies where id = other;
  select count(*) into n from public.user_avoided_foods where user_allergy_id = other;
  insert into test_results(test, pass, note) values ('Removing the typed allergy removes its foods to avoid', n = 0, n || ' left');

  insert into public.user_allergies(user_id, other_name) values (ua, 'TEST Sesame') returning id into other;
  insert into public.user_avoided_foods(user_allergy_id, user_id, food_id) values (other, ua, f1);
  delete from auth.users where id = ua;
  select count(*) into n from public.user_avoided_foods where user_id = ua;
  insert into test_results(test, pass, note) values ('Deleting an account removes its foods to avoid', n = 0, n || ' left');

  -- ---------- clean up ----------
  delete from auth.users where id in (ub, adm);
  delete from public.foods where name like 'TEST%';
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.foods where name like 'TEST%') into n;
  insert into test_results(test, pass, note) values ('Pretend users and TEST foods cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
