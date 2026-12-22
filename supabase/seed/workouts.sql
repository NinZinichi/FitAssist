-- Coach's workout library: 54 exercises, 12 routines, 134 routine lines.
-- Careful since 3.5: exercises and routines are changed on the Web Admin; loading this again overwrites those edits.
-- Dumbbell exercises use 1 or 2 dumbbells at once (dumbbell_count; Allen, 2026-12-19).
-- Source: Workout-Alternatives-FitAssist.pdf (8 pages), copied by hand.
-- Decisions (Allen, 2026-12-17):
--   - "Pike Push-up (modified)" and "Diamond Push-up (modified if needed)" are saved as plain
--     "Pike Push-up" and "Diamond Push-up" (no modified versions for now).
--   - Beginner Dumbbell Bicycle Crunch is "12 each side" (the PDF says "12"; same as bodyweight).
--   - Superman Hold and Plank targets are seconds.
-- Load: supabase db query --remote --yes -f supabase/seed/workouts.sql
-- Running it again updates the same rows instead of adding copies.

begin;

-- Since tweak 1 (2026-12-22) 40 of these exercises have the dataset's names; this file would add the old ones again.
-- On a new, empty database: load this file first, then exercises.sql.
do $$
begin
  if exists (select 1 from public.exercises where dataset_id is not null) then
    raise exception 'Stopped, nothing changed: the exercise dataset is already loaded';
  end if;
end;
$$;

-- ---------- exercises ----------
insert into public.exercises (name, uses_dumbbell, dumbbell_count) values
  -- bodyweight (33)
  ('Bodyweight Squat', false, null),
  ('Reverse Lunge', false, null),
  ('Glute Bridge', false, null),
  ('Standing Calf Raise', false, null),
  ('Superman Hold', false, null),
  ('Reverse Snow Angels', false, null),
  ('Wall Push-up', false, null),
  ('Knee Push-up', false, null),
  ('Pike Push-up', false, null),
  ('Self-Resisted Biceps Curl', false, null),
  ('Close-Grip Knee Push-up', false, null),
  ('Reverse Crunch', false, null),
  ('Bicycle Crunch', false, null),
  ('Single-Leg Glute Bridge', false, null),
  ('Hamstring Walkout', false, null),
  ('Single-Leg Calf Raise', false, null),
  ('Plank Shoulder Taps', false, null),
  ('Chin-up', false, null),
  ('Standard Push-up', false, null),
  ('Wide Push-up', false, null),
  ('Incline Push-up', false, null),
  ('Prone W Raises', false, null),
  ('Diamond Push-up', false, null),
  ('Close-Grip Push-up', false, null),
  ('Plank', false, null),
  ('Bulgarian Split Squat', false, null),
  ('Jump Squat', false, null),
  ('Elevated Pike Push-up', false, null),
  ('Leg Raises', false, null),
  ('Decline Push-up', false, null),
  ('Prone Y Raises', false, null),
  ('Prone Swimmers', false, null),
  ('Bodyweight Triceps Extension', false, null),
  -- dumbbell (21)
  ('Dumbbell Goblet Squat', true, 1),
  ('Dumbbell Reverse Lunge', true, 2),
  ('Dumbbell Romanian Deadlift', true, 2),
  ('Dumbbell Bent-Over Row', true, 2),
  ('Dumbbell Reverse Fly', true, 2),
  ('Dumbbell Floor Press', true, 2),
  ('Dumbbell Shoulder Press', true, 2),
  ('Dumbbell Biceps Curl', true, 2),
  ('Dumbbell Overhead Triceps Extension', true, 1),
  ('Dumbbell Sumo Squat', true, 1),
  ('Dumbbell Standing Calf Raise', true, 2),
  ('Dumbbell Lateral Raise', true, 2),
  ('Dumbbell Hammer Curl', true, 2),
  ('Dumbbell Squeeze Press', true, 2),
  ('Single-Arm Dumbbell Row', true, 1),
  ('Dumbbell Bulgarian Split Squat', true, 2),
  ('Dumbbell Single-Leg Calf Raise', true, 1),
  ('Weighted Crunch', true, 1),
  ('Dumbbell Pullover', true, 1),
  ('Concentration Curl', true, 1),
  ('Dumbbell Triceps Kickback', true, 2)
on conflict (name) do update set uses_dumbbell = excluded.uses_dumbbell,
                                 dumbbell_count = excluded.dumbbell_count;

-- ---------- routines ----------
insert into public.routines (fitness_level, equipment, day_number, title) values
  ('beginner',     'bodyweight', 1, null),
  ('beginner',     'dumbbells',  1, null),
  ('intermediate', 'bodyweight', 1, 'Legs, Shoulders, Biceps, and Abs'),
  ('intermediate', 'bodyweight', 2, 'Chest, Back, Triceps, and Abs'),
  ('intermediate', 'dumbbells',  1, 'Legs, Shoulders, Biceps, and Abs'),
  ('intermediate', 'dumbbells',  2, 'Chest, Back, Triceps, and Abs'),
  ('advanced',     'bodyweight', 1, 'Legs, Shoulders, and Abs'),
  ('advanced',     'bodyweight', 2, 'Chest, Back, Biceps, and Abs'),
  ('advanced',     'bodyweight', 3, 'Back, Triceps, and Abs'),
  ('advanced',     'dumbbells',  1, 'Legs, Shoulders, and Abs'),
  ('advanced',     'dumbbells',  2, 'Chest, Back, Biceps, and Abs'),
  ('advanced',     'dumbbells',  3, 'Back, Triceps, and Abs')
on conflict (fitness_level, equipment, day_number) do update set title = excluded.title;

-- ---------- routine lines ----------
-- (level, equipment, day, position, exercise, muscle group, sets, min, max, unit, per side)
create temp table seed_lines (
  lvl text, eq text, day smallint, pos smallint, ex text, mg text,
  sets smallint, tmin smallint, tmax smallint, unit text, side text
) on commit drop;

insert into seed_lines values
  -- BEGINNER — Bodyweight
  ('beginner','bodyweight',1, 1,'Bodyweight Squat','Legs',2,12,12,'reps',null),
  ('beginner','bodyweight',1, 2,'Reverse Lunge','Legs',2,10,10,'reps','leg'),
  ('beginner','bodyweight',1, 3,'Glute Bridge','Legs',2,12,12,'reps',null),
  ('beginner','bodyweight',1, 4,'Standing Calf Raise','Calves',2,15,15,'reps',null),
  ('beginner','bodyweight',1, 5,'Superman Hold','Back',2,12,12,'seconds',null),
  ('beginner','bodyweight',1, 6,'Reverse Snow Angels','Back',2,12,12,'reps',null),
  ('beginner','bodyweight',1, 7,'Wall Push-up','Chest',2,12,12,'reps',null),
  ('beginner','bodyweight',1, 8,'Knee Push-up','Chest',2,8,10,'reps',null),
  ('beginner','bodyweight',1, 9,'Pike Push-up','Shoulders',2,8,8,'reps',null),
  ('beginner','bodyweight',1,10,'Self-Resisted Biceps Curl','Biceps',2,12,12,'reps',null),
  ('beginner','bodyweight',1,11,'Close-Grip Knee Push-up','Triceps',2,8,8,'reps',null),
  ('beginner','bodyweight',1,12,'Reverse Crunch','Abs',2,12,12,'reps',null),
  ('beginner','bodyweight',1,13,'Bicycle Crunch','Abs',2,12,12,'reps','side'),
  -- BEGINNER — Bodyweight + Dumbbells
  ('beginner','dumbbells',1, 1,'Dumbbell Goblet Squat','Legs',2,12,12,'reps',null),
  ('beginner','dumbbells',1, 2,'Dumbbell Reverse Lunge','Legs',2,10,10,'reps','leg'),
  ('beginner','dumbbells',1, 3,'Dumbbell Romanian Deadlift','Legs',2,12,12,'reps',null),
  ('beginner','dumbbells',1, 4,'Standing Calf Raise','Calves',2,15,15,'reps',null),
  ('beginner','dumbbells',1, 5,'Dumbbell Bent-Over Row','Back',2,12,12,'reps',null),
  ('beginner','dumbbells',1, 6,'Dumbbell Reverse Fly','Back',2,12,12,'reps',null),
  ('beginner','dumbbells',1, 7,'Knee Push-up','Chest',2,8,10,'reps',null),
  ('beginner','dumbbells',1, 8,'Dumbbell Floor Press','Chest',2,12,12,'reps',null),
  ('beginner','dumbbells',1, 9,'Dumbbell Shoulder Press','Shoulders',2,12,12,'reps',null),
  ('beginner','dumbbells',1,10,'Dumbbell Biceps Curl','Biceps',2,12,12,'reps',null),
  ('beginner','dumbbells',1,11,'Dumbbell Overhead Triceps Extension','Triceps',2,12,12,'reps',null),
  ('beginner','dumbbells',1,12,'Reverse Crunch','Abs',2,12,12,'reps',null),
  ('beginner','dumbbells',1,13,'Bicycle Crunch','Abs',2,12,12,'reps','side'),
  -- INTERMEDIATE — Bodyweight, Day 1
  ('intermediate','bodyweight',1, 1,'Bodyweight Squat','Legs',3,15,15,'reps',null),
  ('intermediate','bodyweight',1, 2,'Reverse Lunge','Legs',3,12,12,'reps','leg'),
  ('intermediate','bodyweight',1, 3,'Single-Leg Glute Bridge','Legs',3,12,12,'reps','leg'),
  ('intermediate','bodyweight',1, 4,'Hamstring Walkout','Legs',3,10,10,'reps',null),
  ('intermediate','bodyweight',1, 5,'Single-Leg Calf Raise','Calves',3,15,15,'reps','leg'),
  ('intermediate','bodyweight',1, 6,'Pike Push-up','Shoulders',3,10,10,'reps',null),
  ('intermediate','bodyweight',1, 7,'Plank Shoulder Taps','Shoulders',3,12,12,'reps','side'),
  ('intermediate','bodyweight',1, 8,'Self-Resisted Biceps Curl','Biceps',3,12,12,'reps',null),
  ('intermediate','bodyweight',1, 9,'Chin-up','Biceps',3,8,8,'reps',null),
  ('intermediate','bodyweight',1,10,'Reverse Crunch','Abs',3,15,15,'reps',null),
  ('intermediate','bodyweight',1,11,'Bicycle Crunch','Abs',3,15,15,'reps','side'),
  -- INTERMEDIATE — Bodyweight, Day 2
  ('intermediate','bodyweight',2, 1,'Standard Push-up','Chest',3,10,12,'reps',null),
  ('intermediate','bodyweight',2, 2,'Wide Push-up','Chest',3,10,10,'reps',null),
  ('intermediate','bodyweight',2, 3,'Incline Push-up','Chest',3,12,12,'reps',null),
  ('intermediate','bodyweight',2, 4,'Superman Hold','Back',3,15,15,'seconds',null),
  ('intermediate','bodyweight',2, 5,'Reverse Snow Angels','Back',3,15,15,'reps',null),
  ('intermediate','bodyweight',2, 6,'Prone W Raises','Back',3,12,12,'reps',null),
  ('intermediate','bodyweight',2, 7,'Diamond Push-up','Triceps',3,8,10,'reps',null),
  ('intermediate','bodyweight',2, 8,'Close-Grip Push-up','Triceps',3,10,10,'reps',null),
  ('intermediate','bodyweight',2, 9,'Reverse Crunch','Abs',3,15,15,'reps',null),
  ('intermediate','bodyweight',2,10,'Plank','Abs',3,30,45,'seconds',null),
  -- INTERMEDIATE — Bodyweight + Dumbbells, Day 1
  ('intermediate','dumbbells',1, 1,'Dumbbell Goblet Squat','Legs',3,12,12,'reps',null),
  ('intermediate','dumbbells',1, 2,'Dumbbell Reverse Lunge','Legs',3,10,10,'reps','leg'),
  ('intermediate','dumbbells',1, 3,'Dumbbell Romanian Deadlift','Legs',3,12,12,'reps',null),
  ('intermediate','dumbbells',1, 4,'Dumbbell Sumo Squat','Legs',3,12,12,'reps',null),
  ('intermediate','dumbbells',1, 5,'Dumbbell Standing Calf Raise','Calves',3,15,15,'reps',null),
  ('intermediate','dumbbells',1, 6,'Dumbbell Shoulder Press','Shoulders',3,12,12,'reps',null),
  ('intermediate','dumbbells',1, 7,'Dumbbell Lateral Raise','Shoulders',3,12,12,'reps',null),
  ('intermediate','dumbbells',1, 8,'Dumbbell Biceps Curl','Biceps',3,12,12,'reps',null),
  ('intermediate','dumbbells',1, 9,'Dumbbell Hammer Curl','Biceps',3,12,12,'reps',null),
  ('intermediate','dumbbells',1,10,'Reverse Crunch','Abs',3,15,15,'reps',null),
  ('intermediate','dumbbells',1,11,'Bicycle Crunch','Abs',3,15,15,'reps','side'),
  -- INTERMEDIATE — Bodyweight + Dumbbells, Day 2
  ('intermediate','dumbbells',2, 1,'Dumbbell Floor Press','Chest',3,12,12,'reps',null),
  ('intermediate','dumbbells',2, 2,'Standard Push-up','Chest',3,12,12,'reps',null),
  ('intermediate','dumbbells',2, 3,'Dumbbell Squeeze Press','Chest',3,12,12,'reps',null),
  ('intermediate','dumbbells',2, 4,'Dumbbell Bent-Over Row','Back',3,12,12,'reps',null),
  ('intermediate','dumbbells',2, 5,'Single-Arm Dumbbell Row','Back',3,12,12,'reps','arm'),
  ('intermediate','dumbbells',2, 6,'Dumbbell Reverse Fly','Back',3,12,12,'reps',null),
  ('intermediate','dumbbells',2, 7,'Dumbbell Overhead Triceps Extension','Triceps',3,12,12,'reps',null),
  ('intermediate','dumbbells',2, 8,'Close-Grip Push-up','Triceps',3,10,10,'reps',null),
  ('intermediate','dumbbells',2, 9,'Reverse Crunch','Abs',3,15,15,'reps',null),
  ('intermediate','dumbbells',2,10,'Plank','Abs',3,30,45,'seconds',null),
  -- ADVANCED — Bodyweight, Day 1
  ('advanced','bodyweight',1, 1,'Bulgarian Split Squat','Legs',4,12,12,'reps','leg'),
  ('advanced','bodyweight',1, 2,'Jump Squat','Legs',3,12,12,'reps',null),
  ('advanced','bodyweight',1, 3,'Single-Leg Glute Bridge','Legs',3,15,15,'reps','leg'),
  ('advanced','bodyweight',1, 4,'Hamstring Walkout','Legs',3,12,12,'reps',null),
  ('advanced','bodyweight',1, 5,'Single-Leg Calf Raise','Calves',4,15,15,'reps','leg'),
  ('advanced','bodyweight',1, 6,'Pike Push-up','Shoulders',4,10,12,'reps',null),
  ('advanced','bodyweight',1, 7,'Elevated Pike Push-up','Shoulders',3,8,10,'reps',null),
  ('advanced','bodyweight',1, 8,'Plank Shoulder Taps','Shoulders',3,15,15,'reps','side'),
  ('advanced','bodyweight',1, 9,'Reverse Crunch','Abs',3,15,15,'reps',null),
  ('advanced','bodyweight',1,10,'Leg Raises','Abs',3,12,12,'reps',null),
  ('advanced','bodyweight',1,11,'Plank','Abs',3,45,60,'seconds',null),
  -- ADVANCED — Bodyweight, Day 2
  ('advanced','bodyweight',2, 1,'Decline Push-up','Chest',4,10,12,'reps',null),
  ('advanced','bodyweight',2, 2,'Wide Push-up','Chest',3,12,12,'reps',null),
  ('advanced','bodyweight',2, 3,'Diamond Push-up','Chest',3,10,10,'reps',null),
  ('advanced','bodyweight',2, 4,'Superman Hold','Back',3,20,20,'seconds',null),
  ('advanced','bodyweight',2, 5,'Reverse Snow Angels','Back',3,15,15,'reps',null),
  ('advanced','bodyweight',2, 6,'Prone W Raises','Back',3,15,15,'reps',null),
  ('advanced','bodyweight',2, 7,'Prone Y Raises','Back',3,15,15,'reps',null),
  ('advanced','bodyweight',2, 8,'Self-Resisted Biceps Curl','Biceps',3,15,15,'reps',null),
  ('advanced','bodyweight',2, 9,'Chin-up','Biceps',3,8,10,'reps',null),
  ('advanced','bodyweight',2,10,'Reverse Crunch','Abs',3,15,15,'reps',null),
  ('advanced','bodyweight',2,11,'Leg Raises','Abs',3,15,15,'reps',null),
  ('advanced','bodyweight',2,12,'Plank','Abs',3,45,60,'seconds',null),
  -- ADVANCED — Bodyweight, Day 3
  ('advanced','bodyweight',3, 1,'Superman Hold','Back',3,20,20,'seconds',null),
  ('advanced','bodyweight',3, 2,'Reverse Snow Angels','Back',3,15,15,'reps',null),
  ('advanced','bodyweight',3, 3,'Prone W Raises','Back',3,15,15,'reps',null),
  ('advanced','bodyweight',3, 4,'Prone Swimmers','Back',3,15,15,'reps',null),
  ('advanced','bodyweight',3, 5,'Diamond Push-up','Triceps',3,12,12,'reps',null),
  ('advanced','bodyweight',3, 6,'Close-Grip Push-up','Triceps',3,12,12,'reps',null),
  ('advanced','bodyweight',3, 7,'Bodyweight Triceps Extension','Triceps',3,10,12,'reps',null),
  ('advanced','bodyweight',3, 8,'Reverse Crunch','Abs',3,15,15,'reps',null),
  ('advanced','bodyweight',3, 9,'Bicycle Crunch','Abs',3,20,20,'reps','side'),
  ('advanced','bodyweight',3,10,'Plank','Abs',3,60,60,'seconds',null),
  -- ADVANCED — Bodyweight + Dumbbells, Day 1
  ('advanced','dumbbells',1, 1,'Dumbbell Bulgarian Split Squat','Legs',4,10,12,'reps','leg'),
  ('advanced','dumbbells',1, 2,'Dumbbell Goblet Squat','Legs',3,12,12,'reps',null),
  ('advanced','dumbbells',1, 3,'Dumbbell Romanian Deadlift','Legs',3,12,12,'reps',null),
  ('advanced','dumbbells',1, 4,'Dumbbell Reverse Lunge','Legs',3,12,12,'reps','leg'),
  ('advanced','dumbbells',1, 5,'Dumbbell Single-Leg Calf Raise','Calves',4,15,15,'reps','leg'),
  ('advanced','dumbbells',1, 6,'Dumbbell Shoulder Press','Shoulders',4,10,12,'reps',null),
  ('advanced','dumbbells',1, 7,'Dumbbell Lateral Raise','Shoulders',3,12,12,'reps',null),
  ('advanced','dumbbells',1, 8,'Dumbbell Reverse Fly','Shoulders',3,12,12,'reps',null),
  ('advanced','dumbbells',1, 9,'Weighted Crunch','Abs',3,15,15,'reps',null),
  ('advanced','dumbbells',1,10,'Leg Raises','Abs',3,15,15,'reps',null),
  ('advanced','dumbbells',1,11,'Plank','Abs',3,60,60,'seconds',null),
  -- ADVANCED — Bodyweight + Dumbbells, Day 2
  ('advanced','dumbbells',2, 1,'Dumbbell Floor Press','Chest',4,10,12,'reps',null),
  ('advanced','dumbbells',2, 2,'Dumbbell Squeeze Press','Chest',3,12,12,'reps',null),
  ('advanced','dumbbells',2, 3,'Standard Push-up','Chest',3,12,12,'reps',null),
  ('advanced','dumbbells',2, 4,'Dumbbell Bent-Over Row','Back',4,10,12,'reps',null),
  ('advanced','dumbbells',2, 5,'Single-Arm Dumbbell Row','Back',3,12,12,'reps','arm'),
  ('advanced','dumbbells',2, 6,'Dumbbell Reverse Fly','Back',3,12,12,'reps',null),
  ('advanced','dumbbells',2, 7,'Dumbbell Pullover','Back',3,12,12,'reps',null),
  ('advanced','dumbbells',2, 8,'Dumbbell Biceps Curl','Biceps',3,12,12,'reps',null),
  ('advanced','dumbbells',2, 9,'Dumbbell Hammer Curl','Biceps',3,12,12,'reps',null),
  ('advanced','dumbbells',2,10,'Concentration Curl','Biceps',3,12,12,'reps','arm'),
  ('advanced','dumbbells',2,11,'Weighted Crunch','Abs',3,15,15,'reps',null),
  ('advanced','dumbbells',2,12,'Leg Raises','Abs',3,15,15,'reps',null),
  ('advanced','dumbbells',2,13,'Plank','Abs',3,60,60,'seconds',null),
  -- ADVANCED — Bodyweight + Dumbbells, Day 3
  ('advanced','dumbbells',3, 1,'Single-Arm Dumbbell Row','Back',4,12,12,'reps','arm'),
  ('advanced','dumbbells',3, 2,'Dumbbell Bent-Over Row','Back',3,12,12,'reps',null),
  ('advanced','dumbbells',3, 3,'Dumbbell Pullover','Back',3,12,12,'reps',null),
  ('advanced','dumbbells',3, 4,'Dumbbell Overhead Triceps Extension','Triceps',3,12,12,'reps',null),
  ('advanced','dumbbells',3, 5,'Dumbbell Triceps Kickback','Triceps',3,12,12,'reps',null),
  ('advanced','dumbbells',3, 6,'Close-Grip Push-up','Triceps',3,12,12,'reps',null),
  ('advanced','dumbbells',3, 7,'Weighted Crunch','Abs',3,15,15,'reps',null),
  ('advanced','dumbbells',3, 8,'Bicycle Crunch','Abs',3,20,20,'reps','side'),
  ('advanced','dumbbells',3, 9,'Plank','Abs',3,60,60,'seconds',null);

-- Stop if any line names an exercise or routine that doesn't exist (typo guard).
do $$
declare bad text;
begin
  select string_agg(s.lvl || '/' || s.eq || '/day ' || s.day || ' #' || s.pos || ' ' || s.ex, '; ') into bad
  from seed_lines s
  left join public.routines r on r.fitness_level = s.lvl and r.equipment = s.eq and r.day_number = s.day
  left join public.exercises e on e.name = s.ex
  where r.id is null or e.id is null;
  if bad is not null then
    raise exception 'Unknown exercise or routine: %', bad;
  end if;
end;
$$;

insert into public.routine_exercises
  (routine_id, position, exercise_id, muscle_group, sets, target_min, target_max, unit, per_side)
select r.id, s.pos, e.id, s.mg, s.sets, s.tmin, s.tmax, s.unit, s.side
from seed_lines s
join public.routines r on r.fitness_level = s.lvl and r.equipment = s.eq and r.day_number = s.day
join public.exercises e on e.name = s.ex
on conflict (routine_id, position) do update set
  exercise_id = excluded.exercise_id, muscle_group = excluded.muscle_group, sets = excluded.sets,
  target_min = excluded.target_min, target_max = excluded.target_max,
  unit = excluded.unit, per_side = excluded.per_side;

commit;
