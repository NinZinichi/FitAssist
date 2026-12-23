-- Step 3.3 checks, Web Admin Foods page: list (search, filters, pages), saving a food with its allergen tags,
-- limits, the "FNRI, edited" mark, rice cups, usual portions, show/hide, deleting, and what happens to logs, foods to avoid and dishes.
-- Creates pretend users and TEST foods, then deletes them. FNRI foods are changed only inside a step that is
-- always undone. No real person's data is read.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/3_3_admin_foods.sql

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
  foods_before int; tags_before int; edited_before int;
  a001 bigint; a020 bigint; r011 bigint; tf bigint; tf2 bigint; allergy bigint; dish bigint; log_id bigint;
  base jsonb := '{"name":" TEST Sinigang mix ","alt_name":"TESTing pampaasim","food_group":"T","edible_portion_pct":null,
                  "energy_kcal":200,"protein_g":5.5,"fat_g":2,"carbs_g":40,"fiber_g":null,"sugars_g":3,"sodium_mg":0}';
  n int; m int; ok boolean; msg text; r record; u record; was timestamptz; bad jsonb; what text;
begin
  select count(*), count(*) filter (where fnri_edited) into foods_before, edited_before from public.foods;
  select count(*) into tags_before from public.food_allergens;
  select id into a001 from public.foods where fct_id = 'A001';
  select id into a020 from public.foods where fct_id = 'A020';
  select id into r011 from public.foods where fct_id = 'R011';

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  -- ================= A NORMAL USER =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  n := 0;
  begin perform public.admin_list_foods(); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_food_uses(a001); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_save_food(null, null, base, '{}', '{}'); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.admin_delete_food(a001); exception when insufficient_privilege then n := n + 1; end;
  insert into test_results(test, pass, note) values ('A normal user cannot use any of the four functions', n = 4, n || ' of 4 refused');

  -- ================= AS AN ADMIN: THE LIST =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);

  select count(*), max(total) into n, m from public.admin_list_foods(p_limit => 25);
  insert into test_results(test, pass, note) values ('A page of 25 and the full count', n = 25 and m = foods_before, n || ' of ' || m);
  select count(*) into n from (
    select id from public.admin_list_foods(p_limit => 10) intersect select id from public.admin_list_foods(p_limit => 10, p_offset => 10)) x;
  insert into test_results(test, pass, note) values ('The next page has other foods', n = 0, n || ' on both pages');

  select x.fct_id into msg from public.admin_list_foods(p_search => ' a020 ', p_limit => 1) x;
  select count(*) into n from public.admin_list_foods(p_search => 'BOILED  rice well-milled') x where x.fct_id = 'A020';
  select count(*) into m from public.admin_list_foods(p_search => 'arroz caldo') x where x.fct_id = 'R011';
  insert into test_results(test, pass, note) values ('Search by FNRI ID, by words in any order, and by Filipino name',
    msg = 'A020' and n = 1 and m = 1, msg || ' / ' || n || ' / ' || m);
  select x.name into msg from public.admin_list_foods(p_search => 'rice', p_limit => 1) x;
  insert into test_results(test, pass, note) values ('Best match first ("rice")', msg ilike 'rice%', msg);
  select count(*) into n from public.admin_list_foods(p_search => '%');
  insert into test_results(test, pass, note) values ('A % sign is searched as it is', n < 50, n || ' found');

  select max(total) into n from public.admin_list_foods(p_group => 'H');
  select count(*) into m from public.foods where food_group = 'H';
  insert into test_results(test, pass, note) values ('Filter: food group', n = m, n || ' eggs');
  select max(total) into n from public.admin_list_foods(p_allergen => 'peanuts');
  select count(*) into m from public.food_allergens where allergen = 'peanuts';
  insert into test_results(test, pass, note) values ('Filter: one allergen (Contains or May contain)', n = m, n || ' foods');
  select max(total) into n from public.admin_list_foods(p_allergen => 'none');
  select foods_before - count(distinct food_id) into m from public.food_allergens;
  insert into test_results(test, pass, note) values ('Filter: no tags', n = m, n || ' foods');

  -- ================= SAVING =================
  tf := public.admin_save_food(null, null, base, '{eggs,dairy}', '{peanuts}');
  select * into r from public.admin_list_foods(p_id => tf);
  insert into test_results(test, pass, note) values ('Add: no FNRI ID, spaces trimmed, empty stays empty, 0 stays 0',
    r.fct_id is null and r.name = 'TEST Sinigang mix' and r.fiber_g is null and r.edible_portion_pct is null
    and r.sodium_mg = 0 and r.protein_g = 5.5 and not r.fnri_edited, coalesce(r.fiber_g::text, 'fiber empty'));
  insert into test_results(test, pass, note) values ('Add: its allergen tags are saved with it',
    r.contains_allergens = '{eggs,dairy}' and r.may_contain_allergens = '{peanuts}',
    r.contains_allergens::text || ' / ' || r.may_contain_allergens::text);
  select count(*) into n from public.admin_list_foods(p_source => 'added') x where x.id = tf;
  select count(*) into m from public.admin_list_foods(p_source => 'fnri', p_search => 'TEST Sinigang mix');
  insert into test_results(test, pass, note) values ('Filter: added by an admin', n = 1 and m = 0, n || ' / ' || m);
  select x.added_by_name into msg from public.admin_list_foods(p_search => 'a020', p_limit => 1) x;
  insert into test_results(test, pass, note) values ('Added by: the name of the admin who added it; none on FNRI foods',
    r.added_by_name = 'TEST ADMIN' and msg is null, r.added_by_name);
  update public.foods set added_by = null where id = tf;
  insert into public.foods (name, food_group, energy_kcal, protein_g, fat_g, carbs_g, added_by)
    values ('TEST forged', 'T', 1, 0, 0, 0, ua);
  select count(*) into n from public.foods where (id = tf or name = 'TEST forged') and added_by = adm;
  insert into test_results(test, pass, note) values ('Nobody can write another name or empty it', n = 2, n || ' of 2 right');
  select * into r from public.admin_list_foods(p_id => tf);

  was := r.updated_at;
  perform public.admin_save_food(tf, was, base || '{"energy_kcal":210,"sugars_g":null}', '{}', '{dairy}');
  select * into r from public.admin_list_foods(p_id => tf);
  insert into test_results(test, pass, note) values ('Edit: values and tags replaced; a value can be emptied',
    r.energy_kcal = 210 and r.sugars_g is null and r.contains_allergens = '{}' and r.may_contain_allergens = '{dairy}', r.energy_kcal || ' kcal');
  begin
    perform public.admin_save_food(tf, was - interval '1 second', base, '{}', '{}');
    ok := false; msg := 'was saved';
  exception when others then ok := sqlerrm like 'Someone else%'; msg := sqlerrm;
  end;
  insert into test_results(test, pass, note) values ('A food changed by someone else is not overwritten', ok, msg);

  n := 0; what := '';
  foreach bad in array array[
    '{"name":"  "}', '{"energy_kcal":901}', '{"energy_kcal":null}', '{"protein_g":-1}', '{"fat_g":101}', '{"carbs_g":"NaN"}',
    '{"protein_g":40,"fat_g":30,"carbs_g":36}', '{"fiber_g":101}', '{"sodium_mg":100001}', '{"edible_portion_pct":0}',
    '{"food_group":"Z"}', '{"name":"test SINIGANG mix"}']::jsonb[] loop
    begin
      -- the last one is the same food again; the others get their own name first
      perform public.admin_save_food(null, null, base || '{"name":"TEST bad"}' || bad, '{}', '{}');
      what := what || bad::text;
    exception when others then n := n + 1;
    end;
  end loop;
  insert into test_results(test, pass, note) values ('Impossible, missing and double foods are refused', n = 12, n || ' of 12 refused ' || what);
  begin
    perform public.admin_save_food(null, null, base || '{"name":"TEST half"}', '{eggs}', '{eggs}');
    ok := false;
  exception when others then ok := true;
  end;
  select count(*) into n from public.foods where name = 'TEST half';
  insert into test_results(test, pass, note) values ('When a tag is refused the food is not saved either', ok and n = 0, n || ' saved');

  -- ================= FNRI FOODS (undone after) =================
  begin
    select * into r from public.admin_list_foods(p_id => a020);
    perform public.admin_save_food(a020, r.updated_at, to_jsonb(r), r.contains_allergens, '{peanuts}');
    select * into u from public.foods where id = a020;
    what := 'tags only: ' || u.fnri_edited;
    ok := u.fnri_edited = r.fnri_edited;
    perform public.admin_save_food(a020, u.updated_at, to_jsonb(r) || '{"energy_kcal":160}', '{}', '{}');
    select * into u from public.foods where id = a020;
    m := (u.fnri_edited)::int;
    perform public.admin_save_food(a020, u.updated_at, to_jsonb(r) || '{"portion_grams":170,"portion_name":"plate"}', '{}', '{}');
    select * into u from public.foods where id = a020;
    n := u.cup_grams; what := what || ', name ' || u.portion_name;
    begin
      perform public.admin_save_food(a020, u.updated_at, to_jsonb(r) || '{"portion_grams":null}', '{}', '{}');
      msg := 'was saved';
    exception when others then msg := sqlerrm;
    end;
    raise exception 'undo' using errcode = 'P9999';
  exception when sqlstate 'P9999' then null;
  end;
  insert into test_results(test, pass, note) values ('FNRI food: changing only its tags does not mark it as edited', ok, what);
  insert into test_results(test, pass, note) values ('FNRI food: changing a value marks it "edited"', m = 1, m::text);
  insert into test_results(test, pass, note) values ('Rice: 1 cup follows its usual portion (170 g) and stays "1 cup"; no portion refused',
    n = 170 and what like '%name 1 cup' and msg like '%needs the grams of 1 cup%', n || ' g; ' || msg);

  begin
    perform public.admin_delete_food(a020);
    select count(*) into n from public.foods where id = a020;
    raise exception 'undo' using errcode = 'P9999';
  exception when sqlstate 'P9999' then null;
  end;
  insert into test_results(test, pass, note) values ('White rice can be deleted like any other food', n = 0, n || ' left (undone)');

  -- ================= WHAT USES A FOOD =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  insert into public.food_logs (meal, food_id, grams) values ('lunch', tf, 50) returning id into log_id;
  insert into public.user_allergies (user_id, other_name) values (ua, 'TEST Sour') returning id into allergy;
  insert into public.user_avoided_foods (user_allergy_id, user_id, food_id) values (allergy, ua, tf);
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);

  insert into public.dishes (name, alt_name) values ('TEST Dish', 'TEST Ulam') returning id into dish;
  insert into public.dish_ingredients (dish_id, food_id, grams) values (dish, tf, 100);
  select * into u from public.admin_food_uses(tf);
  insert into test_results(test, pass, note) values ('A food''s page knows its dishes and how many users avoid it',
    u.dishes = '{TEST Ulam}' and u.avoided_by = 1, u.dishes::text || ', ' || u.avoided_by || ' user');
  select * into r from public.admin_list_foods(p_id => tf);
  perform public.admin_save_food(tf, r.updated_at, base || '{"energy_kcal":300}', '{dairy}', '{}');
  select v.kcal_per_100 into n from public.dish_values(dish) v;
  insert into test_results(test, pass, note) values ('Editing a food changes the dishes that use it',
    n = 300 and public.dish_allergen_codes(dish, 'contains') = '{dairy}', n || ' kcal');
  begin
    perform public.admin_delete_food(tf);
    ok := false; msg := 'was deleted';
  exception when foreign_key_violation then ok := true; msg := sqlerrm;
  end;
  insert into test_results(test, pass, note) values ('A food used in a dish cannot be deleted', ok, msg);

  delete from public.dish_ingredients where dish_id = dish;
  perform public.admin_delete_food(tf);
  execute 'reset role';
  select * into r from public.food_logs where id = log_id;
  insert into test_results(test, pass, note) values ('An old log keeps its name and numbers after an edit and a delete',
    r.food_id is null and r.food_name = 'TEST Sinigang mix' and r.kcal_per_100 = 210 and r.grams = 50, r.food_name || ', ' || r.kcal_per_100);
  select count(*) into n from public.user_avoided_foods where user_allergy_id = allergy;
  select count(*) into m from public.food_allergens where food_id = tf;
  insert into test_results(test, pass, note) values ('Its tags and "foods to avoid" rows go with it', n = 0 and m = 0, n || ' / ' || m);
  execute 'set local role authenticated';
  begin
    perform public.admin_delete_food(tf);
    ok := false;
  exception when no_data_found then ok := true;
  end;
  insert into test_results(test, pass, note) values ('Deleting it twice says it no longer exists', ok, '');
  select count(*) into n from public.food_logs;
  insert into test_results(test, pass, note) values ('The admin still cannot see any food log', n = 0, n || ' seen');
  execute 'reset role';

  -- ---------- clean up ----------
  delete from public.dishes where id = dish;
  update public.profiles set first_name = null, middle_name = null, last_name = null where id = adm;
  execute 'set local role authenticated';
  select x.added_by_name into msg from public.admin_list_foods(p_search => 'TEST forged') x;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An admin without a name shows as "admin", not the email', msg = 'admin', msg);
  delete from auth.users where id in (ua, adm);
  select count(*) into n from public.foods where name = 'TEST forged' and added_by is null;
  insert into test_results(test, pass, note) values ('An admin''s account is deleted: the food stays, the name goes', n = 1, n || ' food');
  delete from public.foods where name like 'TEST%';
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.dishes where name like 'TEST%') into n;
  select count(*) into m from public.food_allergens;
  insert into test_results(test, pass, note) values ('Cleaned up: foods, tags and marks are as before',
    n = 0 and m = tags_before and foods_before = (select count(*) from public.foods)
    and edited_before = (select count(*) from public.foods where fnri_edited), n || ' left');
end;
$$;

update public.app_totals set meals_logged = (select n from meals_before) where id;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
