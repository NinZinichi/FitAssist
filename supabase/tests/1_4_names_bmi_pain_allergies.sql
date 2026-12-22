-- Step 1.4 checks: name split, BMI helper, pain areas, allergies.
-- Creates pretend users, checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/1_4_names_bmi_pain_allergies.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua  uuid := gen_random_uuid();
  ub  uuid := gen_random_uuid();
  adm uuid := gen_random_uuid();
  n   int;
  ok  boolean;
  msg text;
  t   text;
  r   record;
begin
  -- ---------- setup ----------
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"Juan","middle_name":"Santos","last_name":"Dela Cruz","contact_number":"0917-000-0000"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub,  'authenticated', 'authenticated', 'test-b@fitassist.test',
       '{"first_name":"TEST","middle_name":"","last_name":"B"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  -- ---------- names ----------
  select full_name || ' | ' || coalesce(contact_number, '-') into t from public.profiles where id = ua;
  insert into test_results(test, pass, note) values ('Sign-up saves first, middle, last name and contact; full name is built', t = 'Juan Santos Dela Cruz | 0917-000-0000', t);

  select full_name into t from public.profiles where id = ub;
  insert into test_results(test, pass, note) values ('Empty middle name gives no extra space', t = 'TEST B', '"' || t || '"');

  -- height and weights for TEST A (done by the owner, like onboarding would)
  update public.profiles set height_cm = 170 where id = ua;
  insert into public.body_weights (user_id, weight_kg, recorded_on) values
    (ua, 80.0, public.ph_today() - 2),
    (ua, 70.0, public.ph_today());

  -- ---------- acting as TEST A ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  begin
    update public.profiles set full_name = 'Someone Else' where id = ua;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Full name cannot be typed over directly', ok, msg);
  execute 'set local role authenticated';

  select * into r from public.get_body_stats();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('BMI today: 70 kg, 170 cm = 24.2 Overweight (Asia-Pacific)',
    r.weight_kg = 70.0 and r.bmi = 24.2 and r.bmi_category = 'Overweight',
    r.weight_kg || ' kg, BMI ' || r.bmi || ' ' || r.bmi_category);
  execute 'set local role authenticated';

  select * into r from public.get_body_stats(null, public.ph_today() - 1);
  execute 'reset role';
  insert into test_results(test, pass, note) values ('BMI for yesterday uses the weight saved before that day (80 kg)',
    r.weight_kg = 80.0 and r.bmi = 27.7 and r.bmi_category = 'Obese',
    r.weight_kg || ' kg, BMI ' || r.bmi || ' ' || r.bmi_category);
  execute 'set local role authenticated';

  select count(*) into n from public.pain_areas;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User can read the 8 pain areas', n = 8, n || ' found');
  execute 'set local role authenticated';

  select count(*) into n from public.allergens;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User can read the 5 listed allergies', n = 5, n || ' found');
  execute 'set local role authenticated';

  begin
    insert into public.pain_areas(code, name, sort_order) values ('test', 'TEST', 99);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot change the pain-area list', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.user_pain_areas(user_id, pain_area) values (ua, 'knee'), (ua, 'back');
    ok := true; msg := 'saved 2';
  exception when others then ok := false; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User can save own pain areas', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.user_pain_areas(user_id, pain_area) values (ua, 'elbow_typo');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A pain area not on the list is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.user_pain_areas(user_id, pain_area) values (ub, 'knee');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User cannot save pain areas for someone else', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.user_allergies(user_id, allergen) values (ua, 'eggs');
    insert into public.user_allergies(user_id, other_name) values (ua, 'Sesame');
    ok := true; msg := 'saved eggs + Sesame';
  exception when others then ok := false; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('User can save a listed allergy and a typed "Others" allergy', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.user_allergies(user_id, other_name) values (ua, '  sesame ');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('The same typed allergy twice is refused (any capitals/spaces)', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.user_allergies(user_id, allergen, other_name) values (ua, 'dairy', 'Milk');
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An allergy row must be listed OR typed, not both', ok, msg);
  execute 'set local role authenticated';

  begin
    insert into public.user_allergies(user_id) values (ua);
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An empty allergy row is refused', ok, msg);

  -- ---------- acting as TEST B ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select (select count(*) from public.user_pain_areas where user_id = ua)
       + (select count(*) from public.user_allergies where user_id = ua) into n;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user cannot see TEST A''s pain areas or allergies', n = 0, n || ' rows seen');
  execute 'set local role authenticated';
  select count(*) into n from public.get_body_stats(ua);
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user cannot get TEST A''s BMI', n = 0, n || ' rows');

  -- ---------- acting as TEST ADMIN ----------
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select * into r from public.get_body_stats(ua);
  select count(*) into n from public.user_pain_areas where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Admin can see TEST A''s BMI and pain areas', r.bmi = 24.2 and n = 2, 'BMI ' || r.bmi || ', ' || n || ' pain areas');

  -- ---------- not signed in ----------
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  begin
    select count(*) into n from public.pain_areas;
    ok := (n = 0); msg := n || ' rows seen';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in cannot read the lists', ok, msg);

  -- ---------- BMI group edges ----------
  ok := public.bmi_category(18.4) = 'Underweight' and public.bmi_category(18.5) = 'Normal Weight'
    and public.bmi_category(22.9) = 'Normal Weight' and public.bmi_category(23.0) = 'Overweight'
    and public.bmi_category(24.9) = 'Overweight' and public.bmi_category(25.0) = 'Obese';
  insert into test_results(test, pass, note) values ('BMI groups switch at 18.5, 23 and 25', ok, '18.4/18.5/22.9/23.0/24.9/25.0 checked');

  -- ---------- delete removes picks ----------
  delete from auth.users where id = ua;
  select (select count(*) from public.user_pain_areas where user_id = ua)
       + (select count(*) from public.user_allergies where user_id = ua) into n;
  insert into test_results(test, pass, note) values ('Deleting an account removes its pain areas and allergies', n = 0, n || ' rows left');

  -- ---------- clean up ----------
  delete from auth.users where id in (ub, adm);
  select count(*) into n from auth.users where email like 'test-%@fitassist.test';
  insert into test_results(test, pass, note) values ('Pretend users cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
