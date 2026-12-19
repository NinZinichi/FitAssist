-- Step 2.6 checks, adjustable dumbbells (Allen, 2026-12-19): the user lists plates (size + pieces);
-- only plates count, not the handle: dumbbell weight = 2 × (plates on one end). 2 handles, so a
-- 2-dumbbell exercise may use each size pieces ÷ 4 times per end (pieces ÷ 2 with 1 dumbbell).
-- Creates pretend users, checks while acting as them, then deletes them.
-- Run: supabase db query --remote --yes -o table -f supabase/tests/2_6b_adjustable_dumbbells.sql

create temp table if not exists test_results (n serial, test text, pass boolean, note text);
truncate test_results;

do $$
declare
  ua     uuid := gen_random_uuid();   -- intermediate, adjustable: 2 kg × 4, 1.25 kg × 4, 4 days
  ub     uuid := gen_random_uuid();   -- for the profile rules
  today  date := public.ph_today();
  adult  date := (public.ph_today() - interval '25 years')::date;
  plates jsonb := '[{"kg": 2, "count": 4}, {"kg": 1.25, "count": 4}]';
  ri1    bigint;                      -- intermediate dumbbells day 1
  good   jsonb;                       -- 1 dumbbell: 2 + 2 per end = 8 kg; 2 dumbbells: 2 + 1.25 = 6.5 kg
  r      public.profiles;
  logv   public.workout_logs;
  n      int;
  m      int;
  ok     boolean;
  msg    text;
begin
  select id into ri1 from public.routines where fitness_level = 'intermediate' and equipment = 'dumbbells' and day_number = 1;
  select jsonb_agg(jsonb_build_object('position', x.position, 'set_number', 1, 'routine_exercise_id', x.id,
           'actual_value', 10)
         || case e.dumbbell_count
              when 1 then '{"dumbbell_kg": 8, "plates_per_end": [2, 2]}'::jsonb
              when 2 then '{"dumbbell_kg": 6.5, "plates_per_end": [2, 1.25]}'::jsonb
              else '{}'::jsonb end
         order by x.position)
    into good from public.routine_exercises x join public.exercises e on e.id = x.exercise_id where x.routine_id = ri1;

  insert into auth.users (instance_id, id, aud, role, email, email_confirmed_at, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', ua, 'authenticated', 'authenticated', 'test-a@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"A"}', now(), now()),
    ('00000000-0000-0000-0000-000000000000', ub, 'authenticated', 'authenticated', 'test-b@fitassist.test', now(),
       '{"first_name":"TEST","last_name":"B"}', now(), now());

  -- ================= SIGN-UP =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.save_onboarding('female', adult, 160, 60, 1.375, 'intermediate', 'dumbbells', array[5, 10]::numeric[],
    4, 'general_fitness', null, null, null, 'adjustable', plates);
  select * into r from public.profiles where id = ua;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Sign-up saves adjustable dumbbells with their plates (weights ignored)',
    r.dumbbell_kind = 'adjustable' and r.dumbbell_plates = plates and cardinality(r.dumbbell_weights_kg) = 0,
    r.dumbbell_kind || ' ' || r.dumbbell_plates::text || ' weights=' || cardinality(r.dumbbell_weights_kg));

  -- Old sign-up call (no kind): fixed dumbbells, as before.
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.save_onboarding('male', adult, 170, 70, 1.55, 'beginner', 'dumbbells', array[5, 10]::numeric[],
    4, 'fat_loss', null, null, null);
  select * into r from public.profiles where id = ub;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Sign-up without a kind keeps fixed dumbbells',
    r.dumbbell_kind = 'fixed' and r.dumbbell_weights_kg = array[5, 10]::numeric[] and r.dumbbell_plates = '[]'::jsonb,
    coalesce(r.dumbbell_kind, '-'));

  -- ================= PROFILE RULES (acting as TEST B) =================
  perform set_config('request.jwt.claims', json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    update public.profiles set dumbbell_kind = 'adjustable', dumbbell_weights_kg = '{}',
      dumbbell_plates = '[{"kg": 2, "count": 2}]' where id = ub;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Adjustable needs 4 plates of one size (both dumbbells loaded)', ok, msg);

  execute 'set local role authenticated';
  begin
    update public.profiles set dumbbell_kind = 'adjustable', dumbbell_weights_kg = '{}',
      dumbbell_plates = '[{"kg": 0.1, "count": 4}]' where id = ub;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A plate under 0.25 kg is refused', ok, msg);

  execute 'set local role authenticated';
  begin
    update public.profiles set dumbbell_kind = 'adjustable', dumbbell_weights_kg = '{}',
      dumbbell_plates = '[{"kg": 2, "count": 4}, {"kg": 2, "count": 4}]' where id = ub;
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('The same plate size twice is refused', ok, msg);

  execute 'set local role authenticated';
  begin
    update public.profiles set dumbbell_kind = 'adjustable' where id = ub;   -- still has fixed weights, no plates
    ok := false; msg := 'was accepted';
  exception when others then ok := true; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Adjustable without plates is refused', ok, msg);

  execute 'set local role authenticated';
  begin
    update public.profiles set dumbbell_kind = 'adjustable', dumbbell_weights_kg = '{}', dumbbell_plates = plates
    where id = ub;
    msg := 'saved';
  exception when others then msg := sqlerrm;
  end;
  select * into r from public.profiles where id = ub;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Users can switch themselves to adjustable plates',
    msg = 'saved' and r.dumbbell_kind = 'adjustable', msg);

  -- ================= SAVING A WORKOUT (TEST A, Day 1 = Routine 1, today) =================
  perform set_config('request.jwt.claims', json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri1, now() - interval '30 minutes', now(),
      (select jsonb_agg(case when s ->> 'dumbbell_kg' = '6.5'
                             then jsonb_set(s, '{plates_per_end}', '[2]') else s end)
       from jsonb_array_elements(good) s));
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'Pick a weight your plates can make'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('Plates that do not add up to the weight are refused (6.5 kg with 2 kg)', ok, msg);

  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri1, now() - interval '30 minutes', now(),
      (select jsonb_agg(case when s ->> 'dumbbell_kg' = '6.5'
                             then s || '{"dumbbell_kg": 8, "plates_per_end": [2, 2]}'::jsonb else s end)
       from jsonb_array_elements(good) s));
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'Pick a weight your plates can make'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('2 dumbbells cannot use 2 + 2 kg per end (needs 8 pieces, owns 4)', ok, msg);

  execute 'set local role authenticated';
  begin
    perform public.save_workout(ri1, now() - interval '30 minutes', now(),
      (select jsonb_agg(s - 'plates_per_end') from jsonb_array_elements(good) s));
    ok := false; msg := 'saved';
  exception when others then ok := sqlerrm = 'Pick a weight your plates can make'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('An adjustable set without its plates is refused', ok, msg);

  execute 'set local role authenticated';
  begin
    select * into logv from public.save_workout(ri1, now() - interval '30 minutes', now(), good);
    msg := 'saved';
  exception when others then msg := sqlerrm;
  end;
  execute 'reset role';
  select count(*) filter (where s.dumbbell_kg = 8 and s.plates_per_end = array[2, 2]::numeric[] and s.dumbbell_count = 1),
         count(*) filter (where s.dumbbell_kg = 6.5 and s.plates_per_end = array[2, 1.25]::numeric[] and s.dumbbell_count = 2)
    into n, m
  from public.workout_sets s where s.workout_log_id = logv.id;
  insert into test_results(test, pass, note) values
    ('Saved: 1 dumbbell 8 kg (2 + 2 per end), 2 dumbbells 6.5 kg (2 + 1.25 per end)',
     msg = 'saved' and n >= 1 and m >= 1, msg || ': ' || n || ' one-dumbbell sets, ' || m || ' two-dumbbell sets');

  select count(*) into n from public.workout_sets s
  where s.workout_log_id = logv.id and s.dumbbell_kg is null and s.plates_per_end is not null;
  insert into test_results(test, pass, note) values ('Bodyweight sets keep no plates', n = 0, n || ' with plates');

  -- Plates typed straight into a set must still add up.
  execute 'set local role authenticated';
  begin
    insert into public.workout_sets (workout_log_id, user_id, position, set_number, exercise_id, routine_exercise_id,
      actual_value, dumbbell_kg, plates_per_end)
    select logv.id, ua, 99, 1, x.exercise_id, x.id, 10, 6.5, array[1.25]::numeric[]
    from public.routine_exercises x join public.exercises e on e.id = x.exercise_id
    where x.routine_id = ri1 and e.dumbbell_count = 2 limit 1;
    ok := false; msg := 'was accepted';
  exception when others then ok := sqlerrm = 'The plates must add up to the dumbbell weight'; msg := sqlerrm;
  end;
  execute 'reset role';
  insert into test_results(test, pass, note) values ('A set whose plates do not add up cannot be added directly', ok, msg);

  -- ---------- clean up ----------
  delete from auth.users where id in (ua, ub);
  select (select count(*) from auth.users where email like 'test-%@fitassist.test')
       + (select count(*) from public.workout_logs where user_id in (ua, ub)) into n;
  insert into test_results(test, pass, note) values ('Pretend users and their workouts cleaned up', n = 0, n || ' left');
end;
$$;

select n, case when pass then 'PASS' else 'FAIL' end as result, test, note
from test_results order by n;
