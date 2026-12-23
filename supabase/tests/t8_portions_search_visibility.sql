-- Usual portions, dishes in the food search, show/hide foods (migration 20261229090000).
-- Creates pretend users, TEST foods and a TEST dish, then deletes them. FNRI foods are only read.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/t8_portions_search_visibility.sql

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
  ua uuid := gen_random_uuid();  adm uuid := gen_random_uuid();
  base jsonb := '{"name":"TEST Zzq raw pork","alt_name":"TEST Zzq baboy","food_group":"F","energy_kcal":200,"protein_g":20,
                  "fat_g":10,"carbs_g":0,"portion_grams":90,"portion_name":" 3 matchboxes ","show_to_users":true}';
  tf bigint; dish bigint; n int; m int; ok boolean; r record; u record; bad jsonb; what text;
begin
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test',
       '{"first_name":"TEST","last_name":"A"}', now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test',
       '{"first_name":"TEST","last_name":"ADMIN"}', now(), now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;
  insert into public.user_allergies (user_id, allergen) values (ua, 'eggs');

  -- ================= USUAL PORTIONS =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  tf := public.admin_save_food(null, null, base, '{eggs}', '{}');
  select * into r from public.admin_list_foods(p_id => tf);
  insert into test_results(test, pass, note) values ('Add: the usual portion and its name are saved; shown to users',
    r.portion_grams = 90 and r.portion_name = '3 matchboxes' and r.show_to_users, r.portion_grams || ' g, ' || r.portion_name);
  perform public.admin_save_food(tf, r.updated_at, base - 'portion_grams' - 'portion_name' - 'show_to_users', '{eggs}', '{}');
  select * into r from public.admin_list_foods(p_id => tf);
  insert into test_results(test, pass, note) values ('A page that does not send them leaves them as they are',
    r.portion_grams = 90 and r.portion_name = '3 matchboxes' and r.show_to_users, r.portion_grams || ' g');
  n := 0; what := '';
  foreach bad in array array['{"portion_grams":0}', '{"portion_grams":1001}', '{"portion_grams":null}', '{"portion_grams":"NaN"}']::jsonb[] loop
    begin
      perform public.admin_save_food(null, null, base || '{"name":"TEST Zzq bad"}' || bad, '{}', '{}');
      what := what || bad::text;
    exception when check_violation then n := n + 1;
    end;
  end loop;
  insert into test_results(test, pass, note) values ('Refused: 0 g, over 1,000 g, a name without grams, not a number', n = 4, n || ' of 4 refused ' || what);

  -- ================= DISHES IN SEARCH =================
  insert into public.dishes (name, alt_name) values ('TEST Zzq plate', 'TEST Zzqsilog') returning id into dish;
  insert into public.dish_ingredients (dish_id, food_id, grams) values (dish, tf, 150);
  update public.foods set portion_grams = 60 where id = tf;
  select v.serving_grams into n from public.dish_values(dish) v;
  insert into test_results(test, pass, note) values ('Changing a usual portion does not change a dish already made', n = 150, n || ' g');

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  select * into u from public.search_dishes('zzqSILOG') s where s.id = dish;
  insert into test_results(test, pass, note) values ('A user finds a dish by its Filipino name, with one serving''s grams',
    u.serving_grams = 150 and u.kcal_per_100 = 200, u.serving_grams || ' g, ' || u.kcal_per_100 || ' kcal/100 g');
  select count(*) into n from public.recommended_dishes() s where s.id = dish;
  insert into test_results(test, pass, note) values ('A dish with the user''s allergy: found in search with its tag, still not recommended',
    u.contains_allergens = '{eggs}' and n = 0, u.contains_allergens::text || ', recommended ' || n);
  select count(*) into n from public.search_dishes('plate zzq') s where s.id = dish;
  select (select count(*) from public.search_dishes('z')) + (select count(*) from public.search_dishes('%%'))
       + (select count(*) from public.search_dishes('zzq soup')) into m;
  insert into test_results(test, pass, note) values ('Words in any order; 1 letter, a % sign or a missing word find nothing', n = 1 and m = 0, n || ' / ' || m);
  insert into test_results(test, pass, note) values ('Someone not signed in cannot run search_dishes',
    not has_function_privilege('anon', 'public.search_dishes(text)', 'execute'), '');

  -- ================= SHOW / HIDE =================
  insert into public.food_logs (meal, food_id, grams) values ('lunch', tf, 50);
  select (select count(*) from public.search_foods('zzq raw')) + (select count(*) from public.recent_foods()) into m;
  update public.foods set show_to_users = false where id = tf;
  select count(*) into n from public.foods where id = tf and show_to_users;
  insert into test_results(test, pass, note) values ('Shown food: in search and recent foods; a user cannot flip the switch', m = 2 and n = 1, m || ' / ' || n);

  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  select * into r from public.admin_list_foods(p_id => tf);
  perform public.admin_save_food(tf, r.updated_at, base || '{"show_to_users":false}', '{eggs}', '{}');
  select count(*) into n from public.admin_list_foods(p_search => 'zzq', p_shown => false);
  select count(*) into m from public.admin_list_foods(p_search => 'zzq', p_shown => true);
  insert into test_results(test, pass, note) values ('Admin: the hidden food is still in the list; the filter works', n = 1 and m = 0, n || ' / ' || m);

  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  select (select count(*) from public.search_foods('zzq raw')) + (select count(*) from public.recent_foods()) into n;
  select count(*) into m from public.food_logs where food_id = tf;
  insert into test_results(test, pass, note) values ('Hidden food: gone from search and recent foods; the log stays', n = 0 and m = 1, n || ' / ' || m);
  select count(*) into n from public.search_foods_public('zzq raw');
  select count(*) into m from public.search_dishes('zzqsilog') s where s.kcal_per_100 = 200;
  insert into test_results(test, pass, note) values ('Hidden food: can still be picked as a food to avoid, and its dish still counts it', n = 1 and m = 1, n || ' / ' || m);
  execute 'reset role';

  -- ================= LIVE SETTINGS (read only) =================
  select count(*) into n from public.foods where fct_id is not null and portion_grams is not null;
  select f.cup_grams, f.portion_grams, f.portion_name into u from public.foods f where f.fct_id = 'A020';
  insert into test_results(test, pass, note) values ('Rice: 1 cup = its usual portion', u.cup_grams = u.portion_grams and u.portion_name = '1 cup',
    u.cup_grams || ' g; ' || n || ' FNRI foods have a usual portion');

  -- ---------- clean up ----------
  delete from public.dishes where id = dish;
  delete from auth.users where id in (ua, adm);
  delete from public.foods where name like 'TEST Zzq%';
  select (select count(*) from auth.users where email like 'test-%@fitassist.test') + (select count(*) from public.dishes where name like 'TEST%')
       + (select count(*) from public.foods where name like 'TEST%') into n;
  insert into test_results(test, pass, note) values ('Cleaned up', n = 0, n || ' left');
end;
$$;

update public.app_totals set meals_logged = (select n from meals_before) where id;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
