-- Step 3.2 (Allen, 2026-12-21): an admin account is only ever an admin. It is never changed to a normal user;
-- another admin can delete it. So the function that changed the role goes away.
drop function public.change_admin_to_user(uuid, uuid);
