-- Step 3.2 (Allen, 2026-12-21): a new admin account starts with a default password (kept in the server's
-- secrets) and must choose a new one at the first login. Until then the account has no admin power at all,
-- so knowing the default password is not enough to see anyone's data.

alter table public.user_roles add column must_change_password boolean not null default false;

-- An admin whose password is still the default one does not count as an admin.
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.user_roles
    where user_id = (select auth.uid()) and role = 'admin' and not must_change_password
  );
$$;

-- Saving a new password (any way: first login or Forgot password) switches the account on.
create or replace function public.password_was_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.user_roles set must_change_password = false
  where user_id = new.id and must_change_password;
  return null;
end;
$$;
revoke execute on function public.password_was_changed() from public, anon, authenticated;

create trigger on_auth_user_password_changed
  after update of encrypted_password on auth.users
  for each row when (old.encrypted_password is distinct from new.encrypted_password)
  execute function public.password_was_changed();

-- "At least one admin" = one who can really log in and work.
create or replace function public.keep_one_admin()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- One at a time: two admins removing each other at the same moment must not both succeed.
  perform pg_advisory_xact_lock(hashtext('fitassist_admin_roles'));
  if not exists (select 1 from public.user_roles where role = 'admin' and not must_change_password) then
    raise exception 'The last admin cannot be removed' using errcode = 'P0001', hint = 'last_admin';
  end if;
  return null;
end;
$$;

create or replace function public.set_new_account_admin(p_actor uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.user_roles
                 where user_id = p_actor and role = 'admin' and not must_change_password) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  if not exists (select 1 from auth.users
                 where id = p_user and last_sign_in_at is null and created_at > now() - interval '5 minutes') then
    raise exception 'Only a new account can become an admin' using errcode = 'P0001', hint = 'not_new';
  end if;
  update public.user_roles set role = 'admin', must_change_password = true where user_id = p_user;
  if not found then
    raise exception 'Account not found' using errcode = 'P0002', hint = 'not_found';
  end if;
end;
$$;

create or replace function public.change_admin_to_user(p_actor uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform pg_advisory_xact_lock(hashtext('fitassist_admin_roles'));
  if not exists (select 1 from public.user_roles
                 where user_id = p_actor and role = 'admin' and not must_change_password) then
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

-- The list also says which admins still have the default password (same function, one more column).
drop function public.admin_list_users(text, text, text, text, text, text, uuid, int, int);
create function public.admin_list_users(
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
  email_confirmed boolean, role text, must_change_password boolean, total bigint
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
           r.role = 'admin' and r.must_change_password as waiting,
           lower(p.full_name || ' ' || coalesce(p.email, '')) as words
    from public.profiles p
    join auth.users u on u.id = p.id
    join public.user_roles r on r.user_id = p.id
  )
  select x.id, x.first_name, x.middle_name, x.last_name, x.email, x.photo_path, x.sex, x.age, x.goal,
         x.fitness_level, (x.created_at at time zone 'Asia/Manila')::date, x.confirmed, x.role, x.waiting,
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
