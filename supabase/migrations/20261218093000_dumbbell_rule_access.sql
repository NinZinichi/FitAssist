-- Step 2.4 fix: the dumbbell-weights rule on profiles runs a helper function, and the
-- database checks that whoever saves a profile may run it. Signed-in users must be able
-- to, or saving onboarding is refused. The helper only answers true/false for the list
-- it is given (no data is read), so this is safe.
grant execute on function public.dumbbell_weights_ok(numeric[]) to authenticated;
