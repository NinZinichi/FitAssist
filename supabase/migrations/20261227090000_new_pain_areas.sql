-- Tweak 5 (Allen, 2026-12-22): 8 new pain areas instead of the old 7.
-- The rules themselves (which exercise is removed for which area) are data: supabase/seed/pain_rules.sql.
--
-- No user and no rule used an old area when this was written. If one does, the delete below is refused
-- (foreign key) and nothing changes, so an answer can never be lost.

delete from public.pain_areas;

insert into public.pain_areas (code, name, sort_order) values
  ('chest',    'Chest',    1),
  ('back',     'Back',     2),
  ('arms',     'Arms',     3),
  ('legs',     'Legs',     4),
  ('neck',     'Neck',     5),
  ('shoulder', 'Shoulder', 6),
  ('waist',    'Waist',    7),
  ('knee',     'Knee',     8);

-- The AI coach's note about pain areas.
update public.rag_documents set body =
  'Users can list pain areas (chest, back, arms, legs, neck, shoulder, waist, knee; sakit, masakit) in Profile & Settings. The safety filter removes every exercise that uses a painful part, even partly (shoulder pain also removes push-ups), so the workout can be shorter; a day with nothing left is a rest day. The app does not show which exercises were removed. The FitAssist team sets this for each exercise. An exercise that stays is not proven safe. The AI coach does not choose replacement (alternate) exercises itself.'
where name = 'pain-areas';
