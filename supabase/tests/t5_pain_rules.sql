-- Tweak 5 checks: the 8 pain areas and the safety filter's starting rules (an exercise that uses a painful part
-- is removed, no replacements). A pretend user goes through all levels, equipment and pain areas, then is deleted.
-- Also tweak 6: the Web Admin's exercise list names the pain areas and filters by one.
-- An admin's later change of a rule can make some of the counts below differ: then update them here.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/t5_pain_rules.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua uuid := gen_random_uuid();
  today date := public.ph_today();
  prog jsonb; a record; lv text; eq text; bad int := 0; seen int := 0; short jsonb := '{}'; n int; msg text; started jsonb; rid bigint;
begin
  select string_agg(name, ', ' order by sort_order) into msg from public.pain_areas;
  insert into test_results(test, pass, note) values ('The 8 pain areas, in order',
    msg = 'Chest, Back, Arms, Legs, Neck, Shoulder, Waist, Knee', msg);

  select string_agg(pain_area || ' ' || c, ', ' order by pain_area) into msg
    from (select pain_area, count(*) c from public.pain_rules group by 1) x;
  insert into test_results(test, pass, note) values ('Rules per area',
    msg = 'arms 766, back 407, chest 259, knee 226, legs 360, neck 95, shoulder 598, waist 272', msg);
  select count(*) into n from public.pain_rules where action <> 'remove';
  insert into test_results(test, pass, note) values ('Every rule removes; no replacements', n = 0, n || ' others');

  select count(*) into n from (values
    ('Plank','shoulder,waist'), ('Dumbbell Floor Press','arms,chest,shoulder'), ('Dumbbell Squeeze Press','arms,chest,shoulder'),
    ('Pike Push-up','arms,shoulder'), ('Elevated Pike Push-up','arms,shoulder'), ('Reverse Snow Angels','back,shoulder'),
    ('Prone W Raises','back,shoulder'), ('Prone Y Raises','back,shoulder'), ('Prone Swimmers','back,shoulder'),
    ('Reverse Lunge','knee,legs'), ('Bulgarian Split Squat','knee,legs'), ('Hamstring Walkout','legs'),
    ('Superman Hold','back'), ('Self-Resisted Biceps Curl','arms'), ('Push-up','arms,chest,shoulder,waist')) v(name, areas)
    join public.exercises e on e.name = v.name
    where v.areas = (select string_agg(k.pain_area, ',' order by k.pain_area) from public.pain_rules k where k.exercise_id = e.id);
  insert into test_results(test, pass, note) values ('Our own 14 exercises, and Push-up, as in the approved table', n = 15, n || ' of 15');

  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at, email_confirmed_at)
  values ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test',
    '{"first_name":"TEST","last_name":"A"}', now(), now(), now());
  insert into public.body_weights (user_id, weight_kg, recorded_on) values (ua, 70, today - 5);
  update public.profiles set sex = 'male', birthdate = (today - interval '25 years')::date, height_cm = 170, activity_factor = 1.55,
    goal = 'fat_loss', fitness_level = 'beginner', equipment = 'bodyweight', days_per_week = 3, onboarding_completed = true where id = ua;
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);

  foreach lv in array array['beginner', 'intermediate', 'advanced'] loop
    foreach eq in array array['bodyweight', 'dumbbells'] loop
      for a in select code from public.pain_areas loop
        update public.profiles set fitness_level = lv, equipment = eq, program_day = 1, program_day_from = today,
          dumbbell_kind = case eq when 'dumbbells' then 'fixed' end, dumbbell_weights_kg = case eq when 'dumbbells' then array[5.0] else '{}' end where id = ua;
        delete from public.user_pain_areas where user_id = ua;
        insert into public.user_pain_areas (user_id, pain_area) values (ua, a.code);
        execute 'set local role authenticated';
        prog := public.my_program();
        execute 'reset role';
        seen := seen + jsonb_array_length(prog -> 'routines');
        -- a line that uses the painful part, or a replaced one
        select bad + count(*) into bad
          from jsonb_array_elements(prog -> 'routines') r, jsonb_array_elements(r -> 'lines') l
          where l ->> 'replaces' is not null
             or exists (select 1 from public.pain_rules k where k.exercise_id = (l ->> 'exercise_id')::bigint and k.pain_area = a.code);
        select least((short ->> a.code)::int, min(jsonb_array_length(r -> 'lines'))) into n
          from jsonb_array_elements(prog -> 'routines') r;
        short := short || jsonb_build_object(a.code, n);
      end loop;
    end loop;
  end loop;
  insert into test_results(test, pass, note) values ('All 12 routines x 8 areas: nothing that uses the painful part is left', bad = 0 and seen = 96,
    seen || ' lists, ' || bad || ' wrong');
  insert into test_results(test, pass, note) values ('Shortest day per area', short =
    '{"arms":3,"back":6,"chest":5,"knee":8,"legs":6,"neck":9,"shoulder":2,"waist":6}', short::text);

  -- Start gives the same short list
  update public.profiles set fitness_level = 'beginner', equipment = 'bodyweight', program_day = 1, program_day_from = today,
    dumbbell_kind = null, dumbbell_weights_kg = '{}' where id = ua;
  delete from public.user_pain_areas where user_id = ua;
  insert into public.user_pain_areas (user_id, pain_area) values (ua, 'knee'), (ua, 'shoulder');
  execute 'set local role authenticated';
  prog := public.my_program();
  rid := (prog #>> '{routines,0,id}')::bigint;
  started := public.start_workout(rid);
  execute 'reset role';
  select string_agg(l ->> 'name', ', ') into msg from jsonb_array_elements(prog #> '{routines,0,lines}') l;
  select count(*) into n from jsonb_array_elements(started) l
    join public.pain_rules k on k.exercise_id = (l ->> 'exercise_id')::bigint and k.pain_area in ('knee', 'shoulder');
  insert into test_results(test, pass, note) values ('Two areas (knee and shoulder): both are removed, also after Start',
    n = 0 and jsonb_array_length(started) = jsonb_array_length(prog #> '{routines,0,lines}'), msg);

  -- the Web Admin's list
  update public.user_roles set role = 'admin' where user_id = ua;
  execute 'set local role authenticated';
  select string_agg(code || ' ' || (select max(total) from public.admin_list_exercises(p_pain_area => code)), ', ' order by sort_order)
    into msg from public.pain_areas;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Web Admin: the list can be filtered by each pain area',
    msg = 'chest 259, back 407, arms 766, legs 360, neck 95, shoulder 598, waist 272, knee 226', msg);
  execute 'set local role authenticated';
  select max(total) into n from public.admin_list_exercises(p_used => true, p_pain_area => 'shoulder');
  select string_agg(array_to_string(x.pain_areas, ','), '') into msg from public.admin_list_exercises('push-up') x where x.name = 'Push-up';
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Together with another filter; Push-up names its areas in order',
    n = 25 and msg = 'chest,arms,shoulder,waist', n || ' / ' || msg);

  delete from auth.users where id = ua;
  select count(*) into n from auth.users where email like 'test-%@fitassist.test';
  insert into test_results(test, pass, note) values ('Pretend user cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
