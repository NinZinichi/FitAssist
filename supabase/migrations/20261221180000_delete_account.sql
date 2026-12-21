-- Step 2.10: Delete account.
-- The delete-account Edge Function (service role) must read the role, so it can refuse admin accounts.
-- Read only: it still cannot change any role.
grant select on public.user_roles to service_role;
