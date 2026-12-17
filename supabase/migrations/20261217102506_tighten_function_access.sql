-- Step 1.9: tighten who can run database functions.
-- Nothing leaked before (these return no user data), but the security check is stricter this way.

-- Simple helpers: signed-in users only (not the public).
revoke execute on function public.bmi_category(numeric) from public, anon;
grant  execute on function public.bmi_category(numeric) to authenticated;
revoke execute on function public.ph_today() from public, anon;
grant  execute on function public.ph_today() to authenticated;

-- Trigger-only functions: nobody calls these directly.
revoke execute on function public.set_updated_at() from public, anon, authenticated;
revoke execute on function public.check_profile_birthdate() from public, anon, authenticated;

-- From now on, new tables and functions start with no access for the public (anon),
-- and new functions start with no access for anyone until granted on purpose.
alter default privileges in schema public revoke all on tables from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke execute on functions from public, anon;
