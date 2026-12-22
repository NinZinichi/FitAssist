-- The safety filter's starting rules (tweak 5, Allen, 2026-12-22): an exercise that uses a painful part,
-- even partly, is REMOVED for a user with pain there. No replacements.
-- Load:  supabase db query --remote --yes -f supabase/seed/pain_rules.sql   (after exercises.sql)
-- Only for an empty table (a new database). When there is any rule it does nothing, so it can never undo
-- an admin's edits. To change a rule, use the exercise's page in the Web Admin.
--
-- Where the rules come from:
--   1) the dataset's body part, main muscle and other muscles;
--   2) Knee is not in the dataset: exercises that work the front thigh (quads), and those done kneeling;
--   3) our own 14 exercises have no body part or muscles: listed by hand below (for the coach to check).
-- "Hip flexors" (mostly in ab exercises) does not count for any area.

with muscles (area, muscle) as (values
  ('chest', 'chest'), ('chest', 'upper chest'), ('chest', 'pectorals'), ('chest', 'serratus anterior'),
  ('back', 'back'), ('back', 'lower back'), ('back', 'upper back'), ('back', 'lats'), ('back', 'latissimus dorsi'),
  ('back', 'traps'), ('back', 'trapezius'), ('back', 'rhomboids'), ('back', 'spine'),
  ('arms', 'biceps'), ('arms', 'triceps'), ('arms', 'brachialis'), ('arms', 'forearms'), ('arms', 'wrists'),
  ('arms', 'wrist extensors'), ('arms', 'wrist flexors'), ('arms', 'hands'), ('arms', 'grip muscles'),
  ('legs', 'quads'), ('legs', 'quadriceps'), ('legs', 'hamstrings'), ('legs', 'glutes'), ('legs', 'calves'),
  ('legs', 'soleus'), ('legs', 'shins'), ('legs', 'ankles'), ('legs', 'ankle stabilizers'), ('legs', 'feet'),
  ('legs', 'abductors'), ('legs', 'adductors'), ('legs', 'groin'), ('legs', 'inner thighs'),
  ('neck', 'levator scapulae'), ('neck', 'sternocleidomastoid'), ('neck', 'traps'), ('neck', 'trapezius'),
  ('shoulder', 'delts'), ('shoulder', 'deltoids'), ('shoulder', 'rear deltoids'), ('shoulder', 'shoulders'),
  ('shoulder', 'rotator cuff'),
  ('waist', 'abs'), ('waist', 'lower abs'), ('waist', 'abdominals'), ('waist', 'obliques'), ('waist', 'core'),
  ('knee', 'quads'), ('knee', 'quadriceps')
),
parts (area, body_part) as (values
  ('chest', 'chest'), ('back', 'back'), ('arms', 'upper arms'), ('arms', 'lower arms'), ('legs', 'upper legs'),
  ('legs', 'lower legs'), ('neck', 'neck'), ('shoulder', 'shoulders'), ('waist', 'waist')
),
own (name, areas) as (values
  ('Plank',                     array['waist', 'shoulder']),
  ('Dumbbell Floor Press',      array['chest', 'arms', 'shoulder']),
  ('Dumbbell Squeeze Press',    array['chest', 'arms', 'shoulder']),
  ('Pike Push-up',              array['shoulder', 'arms']),
  ('Elevated Pike Push-up',     array['shoulder', 'arms']),
  ('Reverse Snow Angels',       array['back', 'shoulder']),
  ('Prone W Raises',            array['back', 'shoulder']),
  ('Prone Y Raises',            array['back', 'shoulder']),
  ('Prone Swimmers',            array['back', 'shoulder']),
  ('Reverse Lunge',             array['legs', 'knee']),
  ('Bulgarian Split Squat',     array['legs', 'knee']),
  ('Hamstring Walkout',         array['legs']),
  ('Superman Hold',             array['back']),
  ('Self-Resisted Biceps Curl', array['arms'])
)
insert into public.pain_rules (exercise_id, pain_area, action)
select r.id, r.area, 'remove'
from (
  select e.id, p.area from public.exercises e join parts p on p.body_part = e.body_part
  union
  select e.id, m.area from public.exercises e
    join muscles m on m.muscle = e.target_muscle or m.muscle = any (e.secondary_muscles)
  union
  select e.id, 'knee' from public.exercises e where e.name ~* 'kneel|on knees'
  union
  select e.id, a.area from public.exercises e join own o on o.name = e.name cross join unnest(o.areas) a (area)
) r
where not exists (select 1 from public.pain_rules);
