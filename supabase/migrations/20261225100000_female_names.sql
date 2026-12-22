-- Tweak 1 (Allen, 2026-12-22): the dataset's 4 female exercises keep "(Female)" in their name.
-- Only the name we gave them is changed, so an admin's own name stays. On a new database this finds nothing:
-- supabase/seed/exercises.sql already has these names.
update public.exercises e set name = v.new_name
from (values
  ('2800', 'Barbell Sitted Alternate Leg Raise v. 2', 'Barbell Sitted Alternate Leg Raise (Female)'),
  ('2801', 'Twisted Leg Raise v. 2', 'Twisted Leg Raise (Female)'),
  ('2327', 'Dumbbell Reverse Grip Row', 'Dumbbell Reverse Grip Row (Female)'),
  ('3236', 'Resistance Band Hip Thrusts On Knees', 'Resistance Band Hip Thrusts On Knees (Female)')
) as v(dataset_id, old_name, new_name)
where e.dataset_id = v.dataset_id and e.name = v.old_name;
