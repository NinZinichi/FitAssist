-- Step 1.3: users and roles
-- Tables: user_roles, profiles, body_weights. Storage bucket: avatars.
-- Rules: RLS on every table; users see only their own rows; users can never change their own role.

-- ---------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------

-- Today's date in the Philippines (all "today" logic uses this).
create or replace function public.ph_today()
returns date
language sql
stable
set search_path = ''
as $$
  select (now() at time zone 'Asia/Manila')::date;
$$;

-- Keeps updated_at current on every update.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------
-- Roles (separate table so users can't edit their own role)
-- ---------------------------------------------------------------
create table public.user_roles (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  role       text not null default 'client' check (role in ('client', 'admin')),
  created_at timestamptz not null default now()
);

-- True when the signed-in user is an admin.
-- security definer so it can read user_roles without being blocked by RLS.
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.user_roles
    where user_id = (select auth.uid()) and role = 'admin'
  );
$$;

revoke execute on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

alter table public.user_roles enable row level security;

create policy "user_roles: read own or admin"
  on public.user_roles for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));

-- Only admins can change roles. Users have no insert/update/delete policy.
create policy "user_roles: admin insert"
  on public.user_roles for insert to authenticated
  with check ((select public.is_admin()));
create policy "user_roles: admin update"
  on public.user_roles for update to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "user_roles: admin delete"
  on public.user_roles for delete to authenticated
  using ((select public.is_admin()));

-- ---------------------------------------------------------------
-- Profiles
-- ---------------------------------------------------------------
create table public.profiles (
  id                   uuid primary key references auth.users (id) on delete cascade,
  email                text,                 -- copied from auth.users for the admin user list
  full_name            text check (char_length(full_name) <= 100),
  contact_number       text check (char_length(contact_number) <= 20),
  sex                  text check (sex in ('male', 'female')),
  birthdate            date,                 -- 18+ enforced by trigger below
  height_cm            numeric(5,1) check (height_cm between 100 and 250),
  activity_factor      numeric(4,3) check (activity_factor in (1.2, 1.375, 1.55, 1.725)),
  fitness_level        text check (fitness_level in ('beginner', 'intermediate', 'advanced')),
  goal                 text check (goal in ('fat_loss', 'muscle_gain', 'endurance', 'general_fitness')),
  days_per_week        smallint check (days_per_week between 3 and 7),
  equipment            text check (equipment in ('bodyweight', 'dumbbells')),
  dumbbell_weights_kg  numeric(5,2)[] not null default '{}',
  photo_path           text,                 -- path inside the avatars bucket
  onboarding_completed boolean not null default false,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);

-- Users must be 18 or older (Philippine date). Also rejects silly dates.
create or replace function public.check_profile_birthdate()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.birthdate is not null then
    if new.birthdate > (public.ph_today() - interval '18 years')::date then
      raise exception 'User must be at least 18 years old'
        using errcode = 'check_violation';
    end if;
    if new.birthdate < date '1900-01-01' then
      raise exception 'Birthdate is not valid'
        using errcode = 'check_violation';
    end if;
  end if;
  return new;
end;
$$;

create trigger profiles_check_birthdate
  before insert or update of birthdate on public.profiles
  for each row execute function public.check_profile_birthdate();

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

alter table public.profiles enable row level security;

create policy "profiles: read own or admin"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select public.is_admin()));

create policy "profiles: update own or admin"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()) or (select public.is_admin()))
  with check (id = (select auth.uid()) or (select public.is_admin()));
-- No insert policy: profiles are created by the sign-up trigger.
-- No delete policy: deleting the auth user (Edge Function) removes the profile.
-- id and email can't be updated by anyone through the API (see column grants below).

-- ---------------------------------------------------------------
-- Weight history
-- ---------------------------------------------------------------
create table public.body_weights (
  id          bigint generated always as identity primary key,
  user_id     uuid not null references auth.users (id) on delete cascade,
  weight_kg   numeric(5,1) not null check (weight_kg between 25 and 300),
  recorded_on date not null default public.ph_today(),
  created_at  timestamptz not null default now(),
  unique (user_id, recorded_on)        -- one weight per day; a new entry that day updates it
);

create index body_weights_user_date_idx on public.body_weights (user_id, recorded_on desc);

alter table public.body_weights enable row level security;

create policy "body_weights: read own or admin"
  on public.body_weights for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));
create policy "body_weights: insert own"
  on public.body_weights for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "body_weights: update own"
  on public.body_weights for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "body_weights: delete own"
  on public.body_weights for delete to authenticated
  using (user_id = (select auth.uid()));

-- ---------------------------------------------------------------
-- Table privileges (anon gets nothing; RLS decides rows for authenticated)
-- ---------------------------------------------------------------
-- Start from nothing (Supabase may add default grants), then grant only what's needed.
revoke all on public.user_roles, public.profiles, public.body_weights from anon, authenticated;
grant select, insert, update, delete on public.user_roles to authenticated;
grant select on public.profiles to authenticated;
-- Column list: id and email are left out on purpose (email follows auth.users).
grant update (full_name, contact_number, sex, birthdate, height_cm, activity_factor,
              fitness_level, goal, days_per_week, equipment, dumbbell_weights_kg,
              photo_path, onboarding_completed)
  on public.profiles to authenticated;
grant select, insert, update, delete on public.body_weights to authenticated;

-- ---------------------------------------------------------------
-- New sign-up: create the profile and the client role
-- ---------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, email, full_name)
  values (new.id, new.email, nullif(new.raw_user_meta_data ->> 'full_name', ''));

  insert into public.user_roles (user_id, role)
  values (new.id, 'client');

  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Keep profiles.email in step when the user changes email.
create or replace function public.handle_user_email_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.profiles set email = new.email where id = new.id;
  return new;
end;
$$;

create trigger on_auth_user_email_changed
  after update of email on auth.users
  for each row
  when (old.email is distinct from new.email)
  execute function public.handle_user_email_change();

revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.handle_user_email_change() from public, anon, authenticated;

-- ---------------------------------------------------------------
-- Storage: avatars (private; each user only their own folder <user_id>/...)
-- Note: deleting an account must also delete the user's files here
-- (done by the delete-account Edge Function in Step 2).
-- ---------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', false, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "avatars: read own or admin"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'avatars'
    and ((storage.foldername(name))[1] = (select auth.uid())::text or (select public.is_admin()))
  );
create policy "avatars: upload own"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatars: update own"
  on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatars: delete own or admin"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'avatars'
    and ((storage.foldername(name))[1] = (select auth.uid())::text or (select public.is_admin()))
  );
