-- Step 2.9: the coach's food ideas come from the recommended meals only (Allen, 2026-12-21).
-- The FNRI table is broad (raw, dried, flours, fatty cuts), so ranking it by "most per 100 g" gave
-- odd suggestions. coach_top_foods() is no longer used; foods a user names are still looked up
-- (coach_foods_in_question).
drop function if exists public.coach_top_foods(text, numeric);
