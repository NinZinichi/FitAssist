-- Step 1.4: name split, BMI helper, pain areas and allergies.
-- (Foods to avoid for typed allergies come in step 1.5, after the foods table exists.)

-- ---------------------------------------------------------------
-- 1) Name: first / middle (optional) / last, plus a read-only full name
-- ---------------------------------------------------------------
alter table public.profiles
  add column first_name  text check (char_length(first_name)  <= 50),
  add column middle_name text check (char_length(middle_name) <= 50),
  add column last_name   text check (char_length(last_name)   <= 50);

-- Keep anything already typed in full_name (no real users yet, but be safe).
update public.profiles set first_name = full_name where full_name is not null and first_name is null;

alter table public.profiles drop column full_name;

-- Full name = first + middle + last, kept up to date by the database.
alter table public.profiles
  add column full_name text generated always as (
    trim(
      coalesce(first_name, '')
      || coalesce(' ' || nullif(trim(middle_name), ''), '')
      || coalesce(' ' || last_name, '')
    )
  ) stored;

-- Column grants: users may edit the three name parts (full_name is computed).
revoke update on public.profiles from authenticated;
grant update (first_name, middle_name, last_name, contact_number, sex, birthdate, height_cm,
              activity_factor, fitness_level, goal, days_per_week, equipment,
              dumbbell_weights_kg, photo_path, onboarding_completed)
  on public.profiles to authenticated;

-- Sign-up: take the names the app sends with the sign-up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, email, first_name, middle_name, last_name, contact_number)
  values (
    new.id,
    new.email,
    nullif(trim(new.raw_user_meta_data ->> 'first_name'), ''),
    nullif(trim(new.raw_user_meta_data ->> 'middle_name'), ''),
    nullif(trim(new.raw_user_meta_data ->> 'last_name'), ''),
    nullif(trim(new.raw_user_meta_data ->> 'contact_number'), '')
  );

  insert into public.user_roles (user_id, role)
  values (new.id, 'client');

  return new;
end;
$$;

-- ---------------------------------------------------------------
-- 2) BMI helper (formula 1 in SPEC 6b, WHO Asia-Pacific groups)
-- Uses height from the profile and the latest weight on or before the given day.
-- Runs with the caller's rights, so users only get their own numbers (admin: anyone's).
-- ---------------------------------------------------------------
create or replace function public.bmi_category(p_bmi numeric)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when p_bmi is null then null
    when p_bmi < 18.5  then 'Underweight'
    when p_bmi < 23.0  then 'Normal Weight'
    when p_bmi < 25.0  then 'Overweight'
    else 'Obese'
  end;
$$;

create or replace function public.get_body_stats(p_user_id uuid default null, p_on date default null)
returns table (weight_kg numeric, height_cm numeric, bmi numeric, bmi_category text, weight_date date)
language sql
stable
set search_path = ''
as $$
  with w as (
    select bw.weight_kg, bw.recorded_on
    from public.body_weights bw
    where bw.user_id = coalesce(p_user_id, (select auth.uid()))
      and bw.recorded_on <= coalesce(p_on, public.ph_today())
    order by bw.recorded_on desc
    limit 1
  )
  select
    w.weight_kg,
    p.height_cm,
    round(w.weight_kg / ((p.height_cm / 100.0) ^ 2), 1) as bmi,
    public.bmi_category(round(w.weight_kg / ((p.height_cm / 100.0) ^ 2), 1)),
    w.recorded_on
  from public.profiles p
  left join w on true
  where p.id = coalesce(p_user_id, (select auth.uid()));
$$;

revoke execute on function public.get_body_stats(uuid, date) from public, anon;
grant execute on function public.get_body_stats(uuid, date) to authenticated;

-- ---------------------------------------------------------------
-- 3) Pain areas (fixed list). "None" = the user picks no pain areas.
-- ---------------------------------------------------------------
create table public.pain_areas (
  code       text primary key,
  name       text not null unique,
  sort_order smallint not null
);

insert into public.pain_areas (code, name, sort_order) values
  ('knee',            'Knee',             1),
  ('lower_back',      'Lower back',       2),
  ('shoulder',        'Shoulder',         3),
  ('wrist_elbow',     'Wrist / Elbow',    4),
  ('neck_upper_back', 'Neck / Upper back',5),
  ('ankle_foot',      'Ankle / Foot',     6),
  ('hip',             'Hip',              7);

create table public.user_pain_areas (
  user_id    uuid not null references auth.users (id) on delete cascade,
  pain_area  text not null references public.pain_areas (code),
  created_at timestamptz not null default now(),
  primary key (user_id, pain_area)
);

-- ---------------------------------------------------------------
-- 4) Allergies: fixed list + "Others" (typed name)
-- ---------------------------------------------------------------
create table public.allergens (
  code       text primary key,
  name       text not null unique,
  sort_order smallint not null
);

insert into public.allergens (code, name, sort_order) values
  ('seafood',    'Seafood / Fish', 1),
  ('eggs',       'Eggs',           2),
  ('dairy',      'Dairy',          3),
  ('peanuts',    'Peanuts',        4),
  ('soy_gluten', 'Soy / Gluten',   5);

-- One row per allergy: either a listed allergen, or a typed "Others" name.
create table public.user_allergies (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  allergen   text references public.allergens (code),
  other_name text check (char_length(trim(other_name)) between 1 and 60),
  created_at timestamptz not null default now(),
  check ((allergen is null) <> (other_name is null))   -- exactly one of the two
);

create unique index user_allergies_listed_uq on public.user_allergies (user_id, allergen) where allergen is not null;
create unique index user_allergies_other_uq  on public.user_allergies (user_id, lower(trim(other_name))) where other_name is not null;

-- ---------------------------------------------------------------
-- Safety rules
-- ---------------------------------------------------------------
alter table public.pain_areas      enable row level security;
alter table public.allergens       enable row level security;
alter table public.user_pain_areas enable row level security;
alter table public.user_allergies  enable row level security;

-- Fixed lists: everyone signed in can read; only the admin can change.
create policy "pain_areas: read" on public.pain_areas for select to authenticated using (true);
create policy "pain_areas: admin write" on public.pain_areas for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "allergens: read" on public.allergens for select to authenticated using (true);
create policy "allergens: admin write" on public.allergens for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));

-- User picks: own rows only; admin can read.
create policy "user_pain_areas: read own or admin" on public.user_pain_areas for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));
create policy "user_pain_areas: add own" on public.user_pain_areas for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "user_pain_areas: remove own" on public.user_pain_areas for delete to authenticated
  using (user_id = (select auth.uid()));

create policy "user_allergies: read own or admin" on public.user_allergies for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));
create policy "user_allergies: add own" on public.user_allergies for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "user_allergies: edit own" on public.user_allergies for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "user_allergies: remove own" on public.user_allergies for delete to authenticated
  using (user_id = (select auth.uid()));

revoke all on public.pain_areas, public.allergens, public.user_pain_areas, public.user_allergies from anon, authenticated;
grant select, insert, update, delete on public.pain_areas, public.allergens to authenticated;
grant select, insert, delete on public.user_pain_areas to authenticated;
grant select, insert, update, delete on public.user_allergies to authenticated;
