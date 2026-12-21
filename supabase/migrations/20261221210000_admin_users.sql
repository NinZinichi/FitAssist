-- Step 3.2: Web Admin, Users page (Allen's choices, 2026-12-21).
-- 1) An admin only views other people's accounts: no editing profiles or photos, no reading their logs.
-- 2) There is always at least one admin.
-- 3) Roles change only through the admin-users Edge Function (it checks the admin's password first):
--    a new admin account is made by an admin; an admin can be changed to a normal user.
-- 4) admin_list_users(): the Users page's list, search and filters.

-- ---------------------------------------------------------------
-- 1) View only
-- ---------------------------------------------------------------
drop policy "profiles: update own or admin" on public.profiles;
create policy "profiles: update own" on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

drop policy "avatars: delete own or admin" on storage.objects;
create policy "avatars: delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- Food logs and workouts are private, like the coach chats.
-- (Total counts for the Dashboard, step 3.7, will come from a function that returns only numbers.)
drop policy "food_logs: read own or admin" on public.food_logs;
create policy "food_logs: read own" on public.food_logs for select to authenticated
  using (user_id = (select auth.uid()));
drop policy "workout_logs: read own or admin" on public.workout_logs;
create policy "workout_logs: read own" on public.workout_logs for select to authenticated
  using (user_id = (select auth.uid()));
drop policy "workout_sets: read own or admin" on public.workout_sets;
create policy "workout_sets: read own" on public.workout_sets for select to authenticated
  using (user_id = (select auth.uid()));

-- ---------------------------------------------------------------
-- 2) Always at least one admin. Holds for everyone, also the Supabase dashboard and database commands,
--    and also when the account itself is deleted.
-- ---------------------------------------------------------------
create or replace function public.keep_one_admin()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- One at a time: two admins removing each other at the same moment must not both succeed.
  perform pg_advisory_xact_lock(hashtext('fitassist_admin_roles'));
  if not exists (select 1 from public.user_roles where role = 'admin') then
    raise exception 'The last admin cannot be removed' using errcode = 'P0001', hint = 'last_admin';
  end if;
  return null;
end;
$$;
revoke execute on function public.keep_one_admin() from public, anon, authenticated;

create trigger user_roles_keep_one_admin_update
  after update on public.user_roles
  for each row when (old.role = 'admin' and new.role <> 'admin')
  execute function public.keep_one_admin();
create trigger user_roles_keep_one_admin_delete
  after delete on public.user_roles
  for each row when (old.role = 'admin')
  execute function public.keep_one_admin();

-- ---------------------------------------------------------------
-- 3) Changing roles: only through these two functions, which only the server (service role) can run.
--    p_actor = the signed-in admin, checked by the Edge Function.
-- ---------------------------------------------------------------
drop policy "user_roles: admin insert" on public.user_roles;
drop policy "user_roles: admin update" on public.user_roles;
drop policy "user_roles: admin delete" on public.user_roles;
revoke insert, update, delete on public.user_roles from authenticated;

-- Gives the admin role to an account the server made just now. Never to an existing user's account.
create or replace function public.set_new_account_admin(p_actor uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.user_roles where user_id = p_actor and role = 'admin') then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  if not exists (select 1 from auth.users
                 where id = p_user and last_sign_in_at is null and created_at > now() - interval '5 minutes') then
    raise exception 'Only a new account can become an admin' using errcode = 'P0001', hint = 'not_new';
  end if;
  update public.user_roles set role = 'admin' where user_id = p_user;
  if not found then
    raise exception 'Account not found' using errcode = 'P0002', hint = 'not_found';
  end if;
end;
$$;

-- An admin becomes a normal user. Not yourself, and never the last admin.
create or replace function public.change_admin_to_user(p_actor uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform pg_advisory_xact_lock(hashtext('fitassist_admin_roles'));
  if not exists (select 1 from public.user_roles where user_id = p_actor and role = 'admin') then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  if p_actor = p_user then
    raise exception 'You cannot change your own role' using errcode = 'P0001', hint = 'own_role';
  end if;
  update public.user_roles set role = 'client' where user_id = p_user and role = 'admin';
  if not found then
    raise exception 'This account is not an admin' using errcode = 'P0002', hint = 'not_found';
  end if;
end;
$$;

revoke execute on function public.set_new_account_admin(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.change_admin_to_user(uuid, uuid)  from public, anon, authenticated;
grant  execute on function public.set_new_account_admin(uuid, uuid) to service_role;
grant  execute on function public.change_admin_to_user(uuid, uuid)  to service_role;

-- ---------------------------------------------------------------
-- 4) The list. Runs with the database's rights only to see whether the email is confirmed
--    (kept with the sign-in data); anyone who is not an admin is refused.
--    Search: every word typed must be in the name or the email.
--    Newest first. "total" = how many match, for the page buttons.
-- ---------------------------------------------------------------
create or replace function public.admin_list_users(
  p_role   text default null,   -- client / admin; null = both
  p_search text default null,
  p_sex    text default null,
  p_age    text default null,   -- '18-25' or '26+'
  p_goal   text default null,
  p_level  text default null,
  p_id     uuid default null,   -- one account (the user's page)
  p_limit  int  default 10,
  p_offset int  default 0
)
returns table (
  id uuid, first_name text, middle_name text, last_name text, email text, photo_path text,
  sex text, age int, goal text, fitness_level text, joined_on date,
  email_confirmed boolean, role text, total bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  return query
  with people as (
    select p.id, p.first_name, p.middle_name, p.last_name, p.email, p.photo_path, p.sex,
           extract(year from age(public.ph_today(), p.birthdate))::int as age,
           p.goal, p.fitness_level, p.created_at,
           u.email_confirmed_at is not null as confirmed, r.role,
           lower(p.full_name || ' ' || coalesce(p.email, '')) as words
    from public.profiles p
    join auth.users u on u.id = p.id
    join public.user_roles r on r.user_id = p.id
  )
  select x.id, x.first_name, x.middle_name, x.last_name, x.email, x.photo_path, x.sex, x.age, x.goal,
         x.fitness_level, (x.created_at at time zone 'Asia/Manila')::date, x.confirmed, x.role,
         count(*) over ()
  from people x
  where (p_id is null or x.id = p_id)
    and (p_role is null or x.role = p_role)
    and (p_sex is null or x.sex = p_sex)
    and (p_goal is null or x.goal = p_goal)
    and (p_level is null or x.fitness_level = p_level)
    and (p_age is null or (p_age = '18-25' and x.age between 18 and 25) or (p_age = '26+' and x.age >= 26))
    and not exists (
      select 1 from regexp_split_to_table(lower(trim(coalesce(p_search, ''))), '\s+') w
      where w <> '' and strpos(x.words, w) = 0)
  order by x.created_at desc, x.id
  limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0);
end;
$$;

revoke execute on function public.admin_list_users(text, text, text, text, text, text, uuid, int, int) from public, anon;
grant  execute on function public.admin_list_users(text, text, text, text, text, text, uuid, int, int) to authenticated;
