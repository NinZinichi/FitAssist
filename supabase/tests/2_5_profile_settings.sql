-- Step 2.5 checks: editing pain areas and allergies, profile photo path, profile edits
-- updating today's calorie target, weight log, email change copied to the profile.
-- Creates pretend users, checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_5_profile_settings.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua    uuid := gen_random_uuid();
  ub    uuid := gen_random_uuid();
  n     int;
  ok    boolean;
  msg   text;
  kcal  numeric;
  kcal2 numeric;
  f1    bigint;
  f2    bigint;
  f3    bigint;
  adult date := public.ph_today() - interval '25 years';
begin
  -- ---------- setup ----------
  insert into auth.users (instance_id, id, aud, role, email, email_confirmed_at, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"A","contact_number":"09000000000"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub, 'authenticated', 'authenticated', 'test-b@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"B"}', now(), now());
  select id into f1 from public.foods where fct_id = 'A001';
  select id into f2 from public.foods where fct_id = 'A020';
  select id into f3 from public.foods where fct_id = 'A002';

  -- ---------- acting as TEST A: the SPEC worked example (male, 25, 170 cm, 70 kg, 1.55, fat loss) ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  perform public.save_onboarding('male', adult, 170, 70.0, 1.55, 'beginner', 'bodyweight', '{}'::numeric[],
    4, 'fat_loss', array['knee', 'waist'], array['eggs'],
    jsonb_build_array(jsonb_build_object('name', 'Sesame', 'food_ids', jsonb_build_array(f1, f2))));

  select string_agg(pain_area, ',' order by pain_area) into msg from public.user_pain_areas where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Sign-up save still saves pain areas (now through save_conditions)',
    msg = 'knee,waist', msg);
  execute 'set local role authenticated';

  -- Edit: new pain areas, new allergies, the typed allergy gets other foods.
  perform public.save_conditions(array['shoulder'], array['dairy', 'peanuts'],
    jsonb_build_array(jsonb_build_object('name', 'Sesame', 'food_ids', jsonb_build_array(f3))));

  select string_agg(pain_area, ',' order by pain_area) into msg from public.user_pain_areas where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Editing pain areas replaces the old ones', msg = 'shoulder', msg);
  execute 'set local role authenticated';

  select string_agg(coalesce(allergen, other_name), ',' order by coalesce(allergen, other_name)) into msg
  from public.user_allergies where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Editing allergies replaces the old ones',
    msg = 'dairy,peanuts,Sesame', msg);
  execute 'set local role authenticated';

  select count(*), bool_and(food_id = f3) into n, ok from public.user_avoided_foods where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Foods to avoid replaced (old ones gone, new one saved)',
    n = 1 and ok, n || ' food(s)');
  execute 'set local role authenticated';

  -- A wrong pain area: refused, and nothing changes (all or nothing).
  begin
    perform public.save_conditions(array['knee', 'not_a_pain_area'], array['eggs'], '[]'::jsonb);
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  select string_agg(pain_area, ',') into msg from public.user_pain_areas where user_id = ua;
  select count(*) into n from public.user_allergies where user_id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A wrong choice is refused and nothing is half-saved',
    ok and msg = 'shoulder' and n = 3, coalesce(msg, 'none') || ', ' || n || ' allergies');
  execute 'set local role authenticated';

  -- "None" for both.
  perform public.save_conditions('{}'::text[], '{}'::text[], '[]'::jsonb);
  select (select count(*) from public.user_pain_areas where user_id = ua)
       + (select count(*) from public.user_allergies where user_id = ua)
       + (select count(*) from public.user_avoided_foods where user_id = ua) into n;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('"None" for both removes every pain area, allergy and food to avoid',
    n = 0, n || ' rows left');
  execute 'set local role authenticated';
  perform public.save_conditions(array['knee'], '{}'::text[], '[]'::jsonb);

  -- ---------- daily target follows profile edits (SPEC 6b formulas 2-5) ----------
  select calories into kcal from public.ensure_daily_target();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Fat loss: 2,046 kcal (SPEC worked example)',
    round(kcal) = 2046, round(kcal)::text);
  execute 'set local role authenticated';

  update public.profiles set goal = 'general_fitness' where id = ua;
  select calories into kcal from public.daily_targets where user_id = ua and target_date = public.ph_today();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('General fitness: exact daily calories, 2,546 kcal (no change)',
    round(kcal) = 2546, round(kcal)::text);
  execute 'set local role authenticated';

  update public.profiles set goal = 'muscle_gain' where id = ua;
  select calories into kcal from public.daily_targets where user_id = ua and target_date = public.ph_today();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Muscle gain: 2,796 kcal (+250), today''s target updated at once',
    round(kcal) = 2796, round(kcal)::text);
  execute 'set local role authenticated';

  update public.profiles set activity_factor = 1.2 where id = ua;
  select calories into kcal2 from public.daily_targets where user_id = ua and target_date = public.ph_today();
  execute 'reset role';
  -- BMR 1,642.5 x 1.2 = 1,971 + 250 = 2,221
  insert into test_results(test, pass, note) values ('Activity change updates today''s target (1,642.5 x 1.2 + 250 = 2,221)',
    round(kcal2) = 2221, round(kcal2)::text);
  execute 'set local role authenticated';

  -- Quick "Log Weight": today's weight row; a second log today replaces it.
  insert into public.body_weights (user_id, weight_kg) values (ua, 72.0)
  on conflict (user_id, recorded_on) do update set weight_kg = excluded.weight_kg;
  select count(*) into n from public.body_weights where user_id = ua and recorded_on = public.ph_today();
  select calories into kcal from public.daily_targets where user_id = ua and target_date = public.ph_today();
  execute 'reset role';
  -- BMR (10*72 + 1062.5 - 125 + 5) = 1,662.5 x 1.2 = 1,995 + 250 = 2,245
  insert into test_results(test, pass, note) values ('Logging weight again today keeps 1 row and updates the target (2,245)',
    n = 1 and round(kcal) = 2245, n || ' row, ' || round(kcal));
  execute 'set local role authenticated';

  -- ---------- profile photo path ----------
  update public.profiles set photo_path = ua::text || '/photo-1734500000000.jpg' where id = ua;
  select photo_path into msg from public.profiles where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Photo in own folder is saved', msg like ua::text || '/%', msg);
  execute 'set local role authenticated';

  begin
    update public.profiles set photo_path = ub::text || '/photo-1.jpg' where id = ua;
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Photo path in someone else''s folder is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    update public.profiles set photo_path = ua::text || '/../' || ub::text || '/photo.jpg' where id = ua;
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Photo path with ".." is refused', ok, msg);
  execute 'set local role authenticated';

  begin
    update public.profiles set photo_path = 'photo.jpg' where id = ua;
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Photo path outside any folder is refused', ok, msg);
  execute 'set local role authenticated';

  update public.profiles set photo_path = null where id = ua;
  select count(*) into n from public.profiles where id = ua and photo_path is null;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Removing the photo (back to initials) is allowed', n = 1, n || ' row');

  -- ---------- other users ----------
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.save_conditions(array['waist'], array['soy_gluten'], '[]'::jsonb);
  execute 'reset role';
  select string_agg(pain_area, ',') into msg from public.user_pain_areas where user_id = ua;
  select count(*) into n from public.user_pain_areas where user_id = ub and pain_area = 'waist';
  insert into test_results(test, pass, note) values ('save_conditions only changes the caller''s own rows',
    msg = 'knee' and n = 1, 'A: ' || coalesce(msg, 'none') || ', B waist: ' || n);

  execute 'set local role authenticated';
  update public.profiles set first_name = 'HACKED' where id = ua;
  execute 'reset role';
  select count(*) into n from public.profiles where id = ua and first_name = 'HACKED';
  insert into test_results(test, pass, note) values ('Another user cannot edit someone''s profile', n = 0, n || ' changed');

  execute 'set local role anon';
  begin
    perform public.save_conditions(array['knee'], '{}'::text[], '[]'::jsonb);
    ok := false; msg := 'ran';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Someone not signed in cannot run save_conditions', ok, msg);

  -- ---------- email change (Supabase changes auth.users; the profile copy follows) ----------
  update auth.users set email = 'test-a2@fitassist.test' where id = ua;
  select email into msg from public.profiles where id = ua;
  insert into test_results(test, pass, note) values ('Changed email is copied to the profile', msg = 'test-a2@fitassist.test', msg);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute format('update public.profiles set email = %L where id = %L', 'x@fitassist.test', ua);
    ok := false; msg := 'saved';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Users cannot change the profile email directly', ok, msg);

  -- ---------- clean up ----------
  delete from auth.users where id in (ua, ub);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.body_weights where user_id in (ua, ub))
       + (select count(*) from public.daily_targets where user_id in (ua, ub))
       + (select count(*) from public.user_allergies where user_id in (ua, ub))
       + (select count(*) from public.user_pain_areas where user_id in (ua, ub)) into n;
  insert into test_results(test, pass, note) values ('Pretend users and their data cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
