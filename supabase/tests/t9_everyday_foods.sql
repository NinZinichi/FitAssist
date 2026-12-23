-- Checks for the everyday food search: names, search words, common first, portions, hidden foods, old logs.
-- Makes pretend users and TEST foods, and removes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/t9_everyday_foods.sql

create temp table test_results (n serial, test text, pass boolean, note text);
grant all on test_results to authenticated;
grant usage on sequence test_results_n_seq to authenticated;

do $$
declare
  ua uuid := gen_random_uuid();  adm uuid := gen_random_uuid();
  t1 bigint; t2 bigint; t3 bigint; lg bigint; n int; m int; ok boolean; msg text; r record; was timestamptz; w record;
  base jsonb := '{"name":"TEST Zzq plain","alt_name":"TEST Zzq karaniwan","food_group":"T","energy_kcal":100,"protein_g":1,"fat_g":1,"carbs_g":1}';
begin
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua,  'authenticated', 'authenticated', 'test-a@fitassist.test', '{"first_name":"TEST","last_name":"A"}', now(), now(), now()),
    ('00000000-0000-0000-0000-000000000000', adm, 'authenticated', 'authenticated', 'test-admin@fitassist.test', '{"first_name":"TEST","last_name":"ADMIN"}', now(), now(), now());
  update public.user_roles set role = 'admin' where user_id = adm;

  -- ================= THE LOADED LIST =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  for w in select * from (values
      ('kanin', 'A020'), ('rice', 'A020'), ('pandesal', 'A042'), ('longganisa', 'F257'), ('yogurt', 'J026'),
      ('coke', 'Q053'), ('softdrinks', 'Q053'), ('kape', 'Q011'), ('siopao', 'R005'), ('itlog', 'H004'), ('pritong bangus', 'G076')) v(word, want)
  loop
    select array_agg(x.fct_id) into r from (select s.fct_id from public.search_foods(w.word) s limit 4) x;
    insert into test_results(test, pass, note) values ('"' || w.word || '" finds ' || w.want || ' at the top',
      case when w.word = 'itlog' then w.want = any(r.array_agg) else r.array_agg[1] = w.want end, array_to_string(r.array_agg, ', '));
  end loop;

  select bool_and(c), count(*) into ok, n from (
    select f.is_common as c from public.search_foods('baka') s join public.foods f on f.id = s.id limit 8) x;
  insert into test_results(test, pass, note) values ('"baka": common foods fill the top', ok and n = 8, n || ' checked');

  select count(*) into n from (
    select s.id, row_number() over () rn, f.is_common c
    from public.search_foods('manok') s join public.foods f on f.id = s.id) a
  where not a.c and exists (select 1 from (
    select row_number() over () rn, f.is_common c from public.search_foods('manok') s join public.foods f on f.id = s.id) b where b.c and b.rn > a.rn);
  insert into test_results(test, pass, note) values ('"manok": no common food comes after a less common one', n = 0, n || ' out of order');

  select s.name, s.alt_name, s.fnri_name, s.portion_grams, s.portion_name, s.energy_kcal into r from public.search_foods('kanin') s limit 1;
  insert into test_results(test, pass, note) values ('Kanin: everyday names, the FNRI name beside it, 1 cup = 160 g',
    r.alt_name = 'Kanin' and r.name = 'White rice, cooked' and r.fnri_name = 'Rice, well-milled, boiled' and r.portion_grams = 160 and r.portion_name = '1 cup',
    concat_ws(' / ', r.alt_name, r.name, r.fnri_name, r.portion_grams));
  select s.more_portions into r from public.search_foods('pritong bangus') s limit 1;
  insert into test_results(test, pass, note) values ('Fried bangus also has 1 matchbox = 30 g', r.more_portions -> 0 ->> 'grams' = '30', r.more_portions::text);

  -- by the way of the FNRI name too
  select count(*) into n from public.search_foods('milkfish fried') s where s.fct_id = 'G076';
  insert into test_results(test, pass, note) values ('The FNRI name still finds it', n = 1, '');
  select count(*) into n from public.search_foods('liempo') s join public.foods f on f.id = s.id where not f.show_to_users;
  select count(*) into m from public.search_foods_public('liempo') s join public.foods f on f.id = s.id where f.fct_id = 'F147';
  insert into test_results(test, pass, note) values ('Raw liempo: not in the food search, still found as a food to avoid', n = 0 and m = 1, n || ' / ' || m);
  execute 'reset role';

  select count(*), string_agg(f.fct_id, ', ') into n, msg from public.foods f
  where f.fct_id is not null and concat_ws(' | ', f.shown_name, f.shown_alt_name)
    ~* '(^|[^a-z])(ckd|unckd|cnd|lvs|w/o?|flvrd?|prep|drnk|jce|pwdr|bbq|cond|grtd|sce|conc|inst|enr|btl|drnd|ttpk|ttb|str|unsweetn|sweetn|sr|sw|reg|veg|choc|MLP|marg|applesce|recon|UHT)([^a-z]|$)';
  insert into test_results(test, pass, note) values ('No shortened word in any name users see', n = 0, coalesce(msg, 'none'));
  select count(*) into n from (select 1 from public.foods where show_to_users group by lower(shown_name), lower(coalesce(shown_alt_name, '')) having count(*) > 1) x;
  insert into test_results(test, pass, note) values ('No two shown foods have the same names', n = 0, n || ' pairs');
  select count(*) filter (where is_common), count(*) filter (where is_common and not show_to_users) into n, m from public.foods where fct_id is not null;
  insert into test_results(test, pass, note) values ('Common foods are all shown', n > 0 and m = 0, n || ' common');
  select count(*) into n from public.foods where fnri_edited and fct_id is not null;
  insert into test_results(test, pass, note) values ('(info) FNRI foods marked "edited"', true, n || ' foods');
  select string_agg(f.fct_id, ', ') into msg from public.coach_foods_in_question('Ilang calories ang kanin at pandesal?') f;
  insert into test_results(test, pass, note) values ('The coach finds kanin and pandesal in a question', msg like '%A020%' and msg like '%A042%', coalesce(msg, 'none'));

  -- ================= AN ADMIN EDITS =================
  perform set_config('request.jwt.claims', json_build_object('sub', adm, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  t1 := public.admin_save_food(null, null, base, '{}', '{}');
  t2 := public.admin_save_food(null, null, base || '{"name":"TEST Zzq second","alt_name":"","everyday_name":"TEST Araw","everyday_name_en":"TEST Daily","search_words":"zzqword, zzq two","is_common":true,"portion_grams":60,"portion_name":"1 piece","more_portions":[{"name":"1 big","grams":90}]}', '{}', '{}');
  select * into r from public.admin_list_foods(p_id => t2);
  insert into test_results(test, pass, note) values ('Add: names, words, common and portions are saved',
    r.everyday_name = 'TEST Araw' and r.everyday_name_en = 'TEST Daily' and r.search_words = 'zzqword, zzq two' and r.is_common
    and r.portion_source = 'team' and r.more_portions -> 0 ->> 'name' = '1 big', r.portion_source);
  was := r.updated_at;
  perform public.admin_save_food(t2, was, base || '{"name":"TEST Zzq second","alt_name":""}', '{}', '{}');
  select * into r from public.admin_list_foods(p_id => t2);
  insert into test_results(test, pass, note) values ('A page opened before this change wipes nothing',
    r.everyday_name = 'TEST Araw' and r.search_words is not null and r.is_common and r.portion_grams = 60 and jsonb_array_length(r.more_portions) = 1, '');
  n := 0;
  for w in select x from unnest(array[
      '{"everyday_name_en":"only small"}', '{"more_portions":[{"name":"","grams":10}]}', '{"more_portions":[{"name":"x","grams":0}]}',
      '{"more_portions":[{"name":"x"}]}', '{"more_portions":{"name":"x"}}']::jsonb[]) x
  loop
    begin perform public.admin_save_food(null, null, base || '{"name":"TEST Zzq bad"}' || w.x, '{}', '{}'); exception when check_violation then n := n + 1; end;
  end loop;
  insert into test_results(test, pass, note) values ('Refused: a small name alone, a size without a name or grams', n = 5, n || ' of 5 refused');
  select count(*) filter (where x.id = t2), count(*) filter (where x.id = t1) into n, m from public.admin_list_foods(p_search => 'zzq', p_common => true) x;
  insert into test_results(test, pass, note) values ('Admin filter: common only', n = 1 and m = 0, n || ' / ' || m);
  select count(*) into n from public.admin_list_foods(p_search => 'zzqword') x where x.id = t2;
  insert into test_results(test, pass, note) values ('The admin finds it by a search word', n = 1, '');
  select x.updated_at, x.name into r from public.admin_list_foods(p_search => 'A020', p_limit => 1) x;

  -- ================= A USER LOGS IT, THEN THE NAME CHANGES =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  select array_agg(s.id) into r from public.search_foods('zzq') s;
  insert into test_results(test, pass, note) values ('Common food first, the other below', r.array_agg = array[t2, t1], '');
  insert into public.food_logs (meal, food_id, grams) values ('lunch', t2, 60) returning id, food_name, food_alt_name into r;
  lg := r.id;
  insert into test_results(test, pass, note) values ('A new log copies the everyday names', r.food_alt_name = 'TEST Araw' and r.food_name = 'TEST Daily', '');
  update public.foods set everyday_name = 'HACKED', is_common = false where id = t2;
  begin perform public.admin_save_food(t2, null, base, '{}', '{}'); ok := false; exception when insufficient_privilege then ok := true; end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A normal user cannot change names or common',
    ok and (select everyday_name = 'TEST Araw' and is_common from public.foods where id = t2), '');
  update public.foods set everyday_name = 'TEST New name' where id = t2;
  insert into test_results(test, pass, note) values ('An old log keeps its name after a rename',
    (select food_alt_name = 'TEST Araw' from public.food_logs where id = lg), '');
  insert into test_results(test, pass, note) values ('Someone not signed in cannot search the food list',
    not has_function_privilege('anon', 'public.search_foods(text)', 'execute') and not has_function_privilege('anon', 'public.recent_foods()', 'execute')
    and not has_function_privilege('anon', 'public.coach_foods_in_question(text)', 'execute'), '');

  -- ================= CLEAN UP =================
  delete from auth.users where id in (ua, adm);
  delete from public.foods where id in (t1, t2);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test') + (select count(*) from public.foods where name like 'TEST Zzq%') into n;
  insert into test_results(test, pass, note) values ('Cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note from test_results order by n;
