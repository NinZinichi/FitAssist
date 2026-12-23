-- T10 checks, meals from the coach: the safe list (common, shown, with a portion, no oils/sugars/condiments,
-- no allergies, no foods to avoid, typed allergies by name) and the meals saved with a chat.
-- Creates pretend users and TEST foods, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/t10_coach_meals.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
grant insert on test_results to authenticated;
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua uuid := gen_random_uuid();
  ub uuid := gen_random_uuid();
  allergy bigint;
  t_ok bigint; t_hidden bigint; t_rare bigint; t_none bigint; t_oil bigint;
  rice bigint; bangus bigint;
  c bigint; n int; m int; ok boolean; msg text; r record;
begin
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub, 'authenticated', 'authenticated', 'test-b@fitassist.test',
       '{"first_name":"TEST","last_name":"B"}', now(), now());

  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g, is_common, show_to_users, portion_grams, portion_name)
    values ('TEST zzkabute', 'D', 50, 5, 1, 5, true, true, 100, '1 cup') returning id into t_ok;
  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g, is_common, show_to_users, portion_grams, portion_name)
    values ('TEST hidden', 'D', 50, 5, 1, 5, true, false, 100, '1 cup') returning id into t_hidden;
  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g, is_common, show_to_users, portion_grams, portion_name)
    values ('TEST not common', 'D', 50, 5, 1, 5, false, true, 100, '1 cup') returning id into t_rare;
  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g, is_common, show_to_users)
    values ('TEST no portion', 'D', 50, 5, 1, 5, true, true) returning id into t_none;
  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g, is_common, show_to_users, portion_grams, portion_name)
    values ('TEST oil', 'K', 800, 0, 90, 0, true, true, 5, '1 teaspoon') returning id into t_oil;
  select id into rice from public.foods where fct_id = 'A020';
  select id into bangus from public.foods where fct_id = 'G075';

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);

  execute 'set local role authenticated';
  select count(*) into n from public.coach_meal_foods() f where f.id in (t_ok, t_hidden, t_rare, t_none, t_oil);
  select count(*) into m from public.coach_meal_foods() f where f.id = t_ok;
  insert into test_results(test, pass, note) values
    ('Only the shown, common food with a portion is on the list (no oil)', n = 1 and m = 1, n || ' of 5 TEST foods');
  select * into r from public.coach_meal_foods() f where f.id = rice;
  insert into test_results(test, pass, note) values ('Rice is on the list in cups',
    r.in_cups and r.portion_name = '1 cup' and r.portion_grams = (select cup_grams from public.foods where id = rice), r.portion_grams || ' g');
  select count(*) into n from public.coach_meal_foods() f where f.id = bangus;
  insert into test_results(test, pass, note) values ('Without allergies fish is on the list', n = 1, '');
  execute 'reset role';

  insert into public.user_allergies (user_id, allergen) values (ua, 'seafood');
  execute 'set local role authenticated';
  select count(*) into n from public.coach_meal_foods() f
    join public.food_allergens a on a.food_id = f.id and a.allergen = 'seafood';
  select count(*) into m from public.coach_meal_foods();
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Seafood allergy: nothing tagged seafood (also May contain)', n = 0 and m > 0, m || ' foods left');

  insert into public.user_allergies (user_id, other_name) values (ua, 'pollen, ZZkabutes') returning id into allergy;
  insert into public.user_avoided_foods (user_allergy_id, user_id, food_id) values (allergy, ua, rice);
  execute 'set local role authenticated';
  select count(*) into n from public.coach_meal_foods() f where f.id = rice;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A food to avoid is gone', n = 0, '');

  execute 'set local role authenticated';
  select count(*) into n from public.coach_meal_foods() f where f.id = t_ok;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A typed allergy hides a food with that word in its name', n = 0, '');

  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.coach_meal_foods() f where f.id in (t_ok, rice, bangus);
  insert into test_results(test, pass, note) values ('Another user''s allergies do not matter', n = 3, n || ' of 3');

  -- ---------- meals saved with a chat ----------
  c := public.coach_save_exchange(null, 'TEST meals', 'TEST q', 'TEST a', '[{"name":"TEST meal"}]'::jsonb);
  c := public.coach_save_exchange(c, 'x', 'TEST q2', 'TEST a2');
  select string_agg(role || ':' || coalesce(meals -> 0 ->> 'name', '-'), ' | ' order by id) into msg
    from public.coach_messages where chat_id = c;
  insert into test_results(test, pass, note) values ('Meals are saved with the coach''s answer only',
    msg = 'user:- | coach:TEST meal | user:- | coach:-', msg);
  begin
    perform public.coach_save_exchange(c, 'x', 'TEST q3', 'TEST a3', '{"not":"a list"}'::jsonb);
    ok := false;
  exception when check_violation then ok := true;
  end;
  insert into test_results(test, pass, note) values ('Meals that are not a list are refused', ok, '');
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.coach_messages where chat_id = c;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Another user cannot read them', n = 0, '');
  insert into test_results(test, pass, note) values ('Not signed in: no list, no saving',
    not has_function_privilege('anon', 'public.coach_meal_foods()', 'execute')
    and not has_function_privilege('anon', 'public.coach_save_exchange(bigint, text, text, text, jsonb)', 'execute'), '');

  delete from auth.users where id in (ua, ub);
  delete from public.foods where id in (t_ok, t_hidden, t_rare, t_none, t_oil);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.foods where name like 'TEST %') into n;
  insert into test_results(test, pass, note) values ('Pretend users and TEST foods cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
