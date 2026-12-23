-- Step 3.4 checks, Web Admin Dishes page: list, live numbers, saving a dish with foods from the list and typed-in
-- ingredients, the same food twice, limits, who added it, allergies (also typed ones), logs, deleting.
-- Creates pretend users, a TEST food and TEST dishes, then deletes them. No real person's data is read.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/3_4_admin_dishes.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;
-- The Dashboard's meals total (3.7) never goes down, so it is put back at the end of this check.
create temp table if not exists meals_before (n bigint);
truncate meals_before;
insert into meals_before select meals_logged from public.app_totals for update;
grant insert on test_results to authenticated;   -- results are written while acting as them
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua uuid := gen_random_uuid();  adm uuid := gen_random_uuid();
  dishes_before int; lines_before int; foods_before int; tags_before int;
  tf bigint; d1 bigint; d2 bigint; log_id bigint; allergy bigint;
  own jsonb := '{"grams":50,"own_name":" TEST Mushroom sauce ","own_kcal":80,"own_protein_g":2,"own_fat_g":4,"own_carbs_g":9,
                 "own_fiber_g":null,"own_contains":["dairy"],"own_may_contain":["peanuts"]}';
  lines jsonb; bad jsonb; base jsonb;
  n int; m int; ok boolean; msg text; r record; u record; was timestamptz; what text;
begin
  select count(*) into dishes_before from public.dishes;
  select count(*) into lines_before from public.dish_ingredients;
  select count(*) into foods_before from public.foods;
  select count(*) into tags_before from public.food_allergens;

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;
  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g, fiber_g)
    values ('TEST egg', 'T', 150, 12, 10, 1, 3) returning id into tf;
  insert into public.food_allergens (food_id, allergen, certainty) values (tf, 'eggs', 'contains');
  -- the same food twice (70 g in all) and a typed-in ingredient: 120 g, 105 + 40 = 145 kcal
  lines := jsonb_build_array(jsonb_build_object('food_id', tf, 'grams', 50), own, jsonb_build_object('food_id', tf, 'grams', 20));

  -- ================= A NORMAL USER =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  n := 0;
  begin perform public.admin_list_dishes(); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_dish_lines(1); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_dish_preview(lines); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_save_dish(null, null, 'TEST x', null, lines); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_delete_dish(1); exception when insufficient_privilege then n := n + 1; end;
  insert into test_results(test, pass, note) values ('A normal user cannot use any of the five functions', n = 5, n || ' of 5 refused');

  -- ================= AS AN ADMIN =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  select * into u from public.admin_dish_preview(lines);
  insert into test_results(test, pass, note) values ('Numbers while typing: same food twice + typed-in ingredient',
    u.serving_grams = 120 and u.energy_kcal = 145 and u.protein_g = 9.4 and u.fat_g = 9 and u.carbs_g = 5.2,
    u.serving_grams || ' g, ' || u.energy_kcal || ' kcal, P ' || u.protein_g || ' F ' || u.fat_g || ' C ' || u.carbs_g);
  insert into test_results(test, pass, note) values ('Allergens while typing, in the app''s order',
    u.contains_allergens = '{eggs,dairy}' and u.may_contain_allergens = '{peanuts}',
    u.contains_allergens::text || ' / ' || u.may_contain_allergens::text);
  select count(*) into n from public.admin_dish_preview('[]') x;
  insert into test_results(test, pass, note) values ('No ingredients: no numbers', n = 0, n || ' rows');
  begin
    perform public.admin_dish_preview('[{"food_id":-5,"grams":10}]'); ok := false;
  exception when no_data_found then ok := true;
  end;
  insert into test_results(test, pass, note) values ('A food that is gone is not counted as 0', ok, '');

  d1 := public.admin_save_dish(null, null, ' TEST Burger steak ', ' TESTing ulam ', lines);
  select * into r from public.admin_list_dishes(p_id => d1);
  insert into test_results(test, pass, note) values ('Saved: the same numbers and allergens as while typing',
    (r.serving_grams, r.energy_kcal, r.protein_g, r.fat_g, r.carbs_g, r.contains_allergens, r.may_contain_allergens)
      = (u.serving_grams, u.energy_kcal, u.protein_g, u.fat_g, u.carbs_g, u.contains_allergens, u.may_contain_allergens),
    r.energy_kcal || ' kcal');
  insert into test_results(test, pass, note) values ('Names trimmed; added by the admin who is logged in',
    r.name = 'TEST Burger steak' and r.alt_name = 'TESTing ulam' and r.added_by_name = 'TEST ADMIN', r.added_by_name);
  select string_agg(x.name || ' ' || x.grams, ', '), bool_and(x.fiber_g is null) filter (where x.food_id is null)
    into msg, ok from public.admin_dish_lines(d1) x;
  insert into test_results(test, pass, note) values ('The lines keep their order; an empty value stays empty',
    ok and msg = 'TEST egg 50, TEST Mushroom sauce 50, TEST egg 20', msg);
  select v.fiber_per_100 is null into ok from public.dish_values(d1) v;
  insert into test_results(test, pass, note) values ('Fiber missing in one ingredient: empty for the dish, not 0', ok, '');
  select count(*) into n from public.admin_list_foods(p_search => 'TEST mushroom');
  select count(*) into m from public.search_foods('TEST mushroom');
  insert into test_results(test, pass, note) values ('A typed-in ingredient is in no food list or search', n = 0 and m = 0, n || ' / ' || m);
  select dishes into r from public.admin_food_uses(tf);
  insert into test_results(test, pass, note) values ('A food used twice in a dish names the dish once', r.dishes = '{TESTing ulam}', r.dishes::text);

  -- ---------- the list ----------
  -- 5 more of its own dishes, so the pages are full even when the app has none
  for i in 1..5 loop
    perform public.admin_save_dish(null, null, 'TEST page ' || i, null, jsonb_build_array(jsonb_build_object('food_id', tf, 'grams', 10)));
  end loop;
  select count(*), max(total) into n, m from public.admin_list_dishes(p_limit => 5);
  insert into test_results(test, pass, note) values ('A page of 5 and the full count', n = 5 and m = dishes_before + 6, n || ' of ' || m);
  select count(*) into n from (select id from public.admin_list_dishes(p_limit => 3)
    intersect select id from public.admin_list_dishes(p_limit => 3, p_offset => 3)) x;
  insert into test_results(test, pass, note) values ('The next page has other dishes', n = 0, n || ' on both pages');
  for r in select x.id from public.admin_list_dishes(p_search => 'TEST page') x loop
    perform public.admin_delete_dish(r.id);
  end loop;
  select count(*) filter (where x.id = d1) into n from public.admin_list_dishes(p_search => 'steak  test') x;
  select count(*) filter (where x.id = d1) into m from public.admin_list_dishes(p_search => 'TESTING ulam') x;
  insert into test_results(test, pass, note) values ('Search by words in any order and by Filipino name', n = 1 and m = 1, n || ' / ' || m);
  select count(*) filter (where x.id = d1) into n from public.admin_list_dishes(p_allergen => 'peanuts', p_limit => 50) x;
  select count(*) filter (where x.id = d1) into m from public.admin_list_dishes(p_allergen => 'soy_gluten', p_limit => 50) x;
  insert into test_results(test, pass, note) values ('Filter: one allergen (Contains or May contain)', n = 1 and m = 0, n || ' / ' || m);
  select count(*), count(*) filter (where x.contains_allergens <> '{}' or x.may_contain_allergens <> '{}') into n, m
    from public.admin_list_dishes(p_allergen => 'none', p_limit => 50) x;
  insert into test_results(test, pass, note) values ('Filter: no allergens', m = 0 and n < dishes_before + 1, n || ' dishes');
  select count(*), count(*) filter (where x.added_by_name = 'admin') into n, m
    from public.admin_list_dishes(p_limit => 50) x join public.dishes d on d.id = x.id where d.starting_meal;
  insert into test_results(test, pass, note) values ('Starting meals say "admin"', n = m, m || ' of ' || n);

  -- ---------- editing ----------
  select x.updated_at into was from public.admin_list_dishes(p_id => d1) x;
  update public.dishes set added_by = null, starting_meal = true where id = d1;
  select x.added_by_name into msg from public.admin_list_dishes(p_id => d1) x;
  insert into test_results(test, pass, note) values ('Nobody can change who added it', msg = 'TEST ADMIN', msg);
  begin
    perform public.admin_save_dish(d1, was - interval '1 second', 'TEST overwrite', null, lines);
    ok := false; msg := 'was saved';
  exception when others then ok := sqlerrm like 'Someone else%'; msg := sqlerrm;
  end;
  insert into test_results(test, pass, note) values ('A dish changed by someone else is not overwritten', ok, msg);

  base := '{"grams":10,"own_name":"TEST ok","own_kcal":100,"own_protein_g":1,"own_fat_g":1,"own_carbs_g":1,"own_contains":[],"own_may_contain":[]}';
  n := 0; what := '';
  foreach bad in array array[
    '{"grams":0}', '{"grams":null}', '{"grams":5001}', '{"grams":"NaN"}', '{"own_name":"  "}', '{"own_name":null}', '{"own_kcal":901}',
    '{"own_kcal":null}', '{"own_protein_g":-1}', '{"own_fat_g":null}', '{"own_carbs_g":"NaN"}', '{"own_fiber_g":101}',
    '{"own_protein_g":40,"own_fat_g":30,"own_carbs_g":36}', '{"own_sodium_mg":100001}', '{"own_contains":["nuts"]}',
    '{"own_contains":["eggs"],"own_may_contain":["eggs"]}', '{"own_contains":null}', '{"food_id":-5}']::jsonb[] loop
    begin
      perform public.admin_save_dish(null, null, 'TEST bad', null, jsonb_build_array(base || bad));
      what := what || bad::text;
    exception when others then n := n + 1;
    end;
  end loop;
  insert into test_results(test, pass, note) values ('Impossible or missing ingredient values are refused', n = 18, n || ' of 18 refused ' || what);
  begin
    perform public.admin_save_dish(null, null, 'TEST both', null, jsonb_build_array(base || jsonb_build_object('food_id', tf)));
    ok := false;
  exception when check_violation then ok := true;
  end;
  insert into test_results(test, pass, note) values ('A line cannot be a listed food and a typed-in one at once', ok, '');
  n := 0;
  begin perform public.admin_save_dish(null, null, 'TEST none', null, '[]'); exception when others then n := n + 1; end;
  begin perform public.admin_save_dish(null, null, 'TEST none', null, null); exception when others then n := n + 1; end;
  begin perform public.admin_save_dish(null, null, '  ', null, lines); exception when others then n := n + 1; end;
  begin perform public.admin_save_dish(null, null, 'test BURGER steak', null, lines); exception when unique_violation then n := n + 1; end;
  insert into test_results(test, pass, note) values ('Refused: no ingredients, no name, the same English name', n = 4, n || ' of 4');
  select count(*) into n from public.dishes where name in ('TEST bad', 'TEST both', 'TEST none');
  insert into test_results(test, pass, note) values ('A refused dish leaves nothing behind', n = 0, n || ' left');
  d2 := public.admin_save_dish(null, null, 'TEST Second', 'TESTing ulam', jsonb_build_array(jsonb_build_object('food_id', tf, 'grams', 100)));
  insert into test_results(test, pass, note) values ('The Filipino name can repeat', d2 is not null, '');

  -- ================= THE PHONE: RECOMMENDED MEALS =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  select count(*) into n from public.recommended_dishes() x where x.id in (d1, d2);
  insert into test_results(test, pass, note) values ('New dishes are recommended right away', n = 2, n || ' of 2');
  n := 0; what := '';
  for r in select * from (values
      ('dairy', null, false, 'typed-in ingredient contains dairy'), ('peanuts', null, false, 'may contain peanuts'),
      ('soy_gluten', null, true, 'no soy'), (null, 'mushroom', false, 'typed'), (null, ' Mushrooms ', false, 'capital, plural'),
      (null, 'squid, MUSHROOM', false, 'two at once'), (null, 'pusit at mushroom', false, 'at'), (null, 'squid', true, 'other allergy'),
      (null, '%', true, 'a sign')) v(code, other, shown, label)
  loop
    insert into public.user_allergies (user_id, allergen, other_name) values (ua, r.code, r.other);
    select exists (select 1 from public.recommended_dishes() x where x.id = d1) into ok;
    if ok = r.shown then n := n + 1; else what := what || r.label || '; '; end if;
    delete from public.user_allergies where user_id = ua;
  end loop;
  insert into test_results(test, pass, note) values ('Allergies hide a dish by its typed-in ingredient: tags and typed names', n = 9, n || ' of 9 right ' || what);
  insert into public.user_allergies (user_id, other_name) values (ua, 'TEST x') returning id into allergy;
  insert into public.user_avoided_foods (user_allergy_id, user_id, food_id) values (allergy, ua, tf);
  select count(*) into n from public.recommended_dishes() x where x.id in (d1, d2);
  insert into test_results(test, pass, note) values ('A food to avoid from the list still hides its dishes', n = 0, n || ' shown');
  delete from public.user_allergies where user_id = ua;

  insert into public.food_logs (meal, dish_id, servings) values ('lunch', d1, 2) returning id, grams, energy_kcal into r;
  log_id := r.id;
  insert into test_results(test, pass, note) values ('A user can log it: 2 servings = 240 g, 290 kcal', r.grams = 240 and round(r.energy_kcal, 6) = 290,
    r.grams || ' g, ' || round(r.energy_kcal, 2) || ' kcal');
  begin
    insert into public.dish_ingredients (dish_id, food_id, grams) values (d1, tf, 10); ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  insert into test_results(test, pass, note) values ('A user cannot add an ingredient', ok, '');

  -- ================= EDIT AND DELETE, THE LOG STAYS =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  select x.updated_at into was from public.admin_list_dishes(p_id => d1) x;
  perform public.admin_save_dish(d1, was, 'TEST Burger steak 2', null, jsonb_build_array(own || '{"grams":100}'));
  select * into r from public.admin_list_dishes(p_id => d1);
  insert into test_results(test, pass, note) values ('Edit: name and all lines replaced',
    r.name = 'TEST Burger steak 2' and r.alt_name is null and r.serving_grams = 100 and r.energy_kcal = 80 and r.contains_allergens = '{dairy}',
    r.serving_grams || ' g, ' || r.energy_kcal || ' kcal');
  perform public.admin_delete_dish(d1);
  begin
    perform public.admin_delete_dish(d1); ok := false;
  exception when no_data_found then ok := true;
  end;
  insert into test_results(test, pass, note) values ('Deleting it twice says it no longer exists', ok, '');
  select count(*) into n from public.food_logs;
  insert into test_results(test, pass, note) values ('The admin still cannot see any food log', n = 0, n || ' seen');
  execute 'reset role';
  select * into r from public.food_logs where id = log_id;
  insert into test_results(test, pass, note) values ('The old log keeps its name, grams and calories after an edit and a delete',
    r.dish_id is null and r.food_name = 'TEST Burger steak' and r.grams = 240 and round(r.energy_kcal, 6) = 290, r.food_name || ', ' || round(r.energy_kcal, 2));
  select count(*) into n from public.dish_ingredients where dish_id = d1;
  insert into test_results(test, pass, note) values ('Its ingredients go with it', n = 0, n || ' left');

  -- ---------- clean up ----------
  update public.profiles set first_name = null, middle_name = null, last_name = null where id = adm;
  execute 'set local role authenticated';
  select x.added_by_name into msg from public.admin_list_dishes(p_id => d2) x;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An admin without a name shows as "admin"', msg = 'admin', msg);
  delete from auth.users where id in (ua, adm);
  select count(*) into n from public.dishes where id = d2 and added_by is null and not starting_meal;
  insert into test_results(test, pass, note) values ('An admin''s account is deleted: the dish stays, the name goes', n = 1, n || ' dish');
  delete from public.dishes where name like 'TEST%';
  delete from public.foods where id = tf;
  select count(*) into n from auth.users where email like 'test-%@fitassist.test';
  insert into test_results(test, pass, note) values ('Cleaned up: dishes, ingredients, foods and tags are as before',
    n = 0 and dishes_before = (select count(*) from public.dishes) and lines_before = (select count(*) from public.dish_ingredients)
    and foods_before = (select count(*) from public.foods) and tags_before = (select count(*) from public.food_allergens), n || ' left');
end;
$$;

update public.app_totals set meals_logged = (select n from meals_before) where id;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
