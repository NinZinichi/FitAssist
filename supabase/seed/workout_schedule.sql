-- Weekly workout schedule (Allen's table, 2026-12-18): for each level and days per week,
-- the routine day for Monday to Sunday, or Rest (empty).
-- Advanced: D1 Legs/Shoulders/Abs, D2 Chest/Back/Biceps/Abs, D3 Back/Triceps/Abs.
-- Intermediate: D1 Legs/Shoulders/Biceps/Abs, D2 Chest/Back/Triceps/Abs.
-- Beginner: Full body (Routine 1) every training day.
-- The same plan is used for bodyweight and dumbbells. Loading again updates, no copies.
-- Load: supabase db query --remote --yes -f supabase/seed/workout_schedule.sql

with plan (fitness_level, days_per_week, mon, tue, wed, thu, fri, sat, sun) as (values
  --                       Mon   Tue   Wed   Thu   Fri   Sat   Sun        (null = Rest)
  ('advanced',     3::smallint, 1,    null, 2,    null, 3,    null, null),
  ('advanced',     4::smallint, 1,    2,    null, 3,    1,    null, null),
  ('advanced',     5::smallint, 1,    2,    3,    null, 1,    2,    null),
  ('advanced',     6::smallint, 1,    2,    3,    1,    2,    3,    null),
  ('advanced',     7::smallint, 1,    2,    3,    1,    2,    3,    1),
  ('intermediate', 3::smallint, 1,    null, 2,    null, 1,    null, null),
  ('intermediate', 4::smallint, 1,    2,    null, 1,    2,    null, null),
  ('intermediate', 5::smallint, 1,    2,    null, 1,    2,    1,    null),
  ('intermediate', 6::smallint, 1,    2,    1,    2,    1,    2,    null),
  ('intermediate', 7::smallint, 1,    2,    1,    2,    1,    2,    1),
  ('beginner',     3::smallint, 1,    null, 1,    null, 1,    null, null),
  ('beginner',     4::smallint, 1,    1,    null, 1,    1,    null, null),
  ('beginner',     5::smallint, 1,    1,    1,    1,    1,    null, null),
  ('beginner',     6::smallint, 1,    1,    1,    1,    1,    1,    null),
  ('beginner',     7::smallint, 1,    1,    1,    1,    1,    1,    1)
)
insert into public.workout_schedule (fitness_level, days_per_week, weekday, day_number)
select p.fitness_level, p.days_per_week, d.weekday, d.day_number::smallint
from plan p
cross join lateral (values (1, p.mon), (2, p.tue), (3, p.wed), (4, p.thu), (5, p.fri), (6, p.sat), (7, p.sun))
  as d (weekday, day_number)
on conflict (fitness_level, days_per_week, weekday) do update set day_number = excluded.day_number;
