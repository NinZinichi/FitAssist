-- Step 1.5: foods (FNRI Philippine Food Composition Table) and foods to avoid.
-- The 1,542 FCT rows are loaded from supabase/seed/foods.sql (made by tools/import_fct.dart).

-- ---------------------------------------------------------------
-- 1) Food groups (the 17 FCT groups)
-- ---------------------------------------------------------------
create table public.food_groups (
  code text primary key,
  name text not null unique
);

insert into public.food_groups (code, name) values
  ('A', 'Cereals and Products'),
  ('B', 'Starchy Roots, Tubers and Products'),
  ('C', 'Nuts, Dried Beans, Seeds and Products'),
  ('D', 'Vegetables and Products'),
  ('E', 'Fruits and Products'),
  ('F', 'Meat and Other Animals and Products'),
  ('G', 'Finfish, Shellfish and Other Aquatic Animals and Products'),
  ('H', 'Eggs and Products'),
  ('J', 'Milk and Products'),
  ('K', 'Fats and Oils'),
  ('M', 'Sugar, Syrup and Confectionery'),
  ('N', 'Condiments and Spices'),
  ('P', 'Alcoholic Beverages'),
  ('Q', 'Non-Alcoholic Beverages'),
  ('R', 'Combination Foods/Mixed Dishes'),   -- the files spell it "Mixed Dishe"
  ('S', 'Baby Foods'),
  ('T', 'Miscellaneous');

-- ---------------------------------------------------------------
-- 2) Foods. All nutrient values are per 100 g edible portion (SPEC 6b formula 6).
-- Empty (null) = FNRI has no value ("-" in the files). Never stored as 0.
-- ---------------------------------------------------------------
create table public.foods (
  id                 bigint generated always as identity primary key,
  fct_id             text unique check (fct_id ~ '^[A-Z][0-9]{3}$'),  -- e.g. A001; empty for foods the admin adds
  name               text not null check (char_length(trim(name)) between 1 and 150),
  alt_name           text check (char_length(trim(alt_name)) between 1 and 150),  -- Filipino name
  food_group         text not null references public.food_groups (code),
  edible_portion_pct numeric check (edible_portion_pct > 0 and edible_portion_pct <= 100),
  energy_kcal        numeric not null check (energy_kcal >= 0),
  protein_g          numeric not null check (protein_g >= 0),
  fat_g              numeric not null check (fat_g >= 0),
  carbs_g            numeric not null check (carbs_g >= 0),   -- total carbohydrate (decided 2026-12-17)
  fiber_g            numeric check (fiber_g >= 0),
  sugars_g           numeric check (sugars_g >= 0),
  sodium_mg          numeric check (sodium_mg >= 0),
  cup_grams          numeric check (cup_grams > 0),           -- rice only; empty until provided
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);

create index foods_food_group_idx on public.foods (food_group);

create trigger foods_set_updated_at
  before update on public.foods
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------
-- 3) Foods to avoid, for a typed ("Others") allergy.
-- The allergy must be the user's own (checked by the two-column link) and an "Others" one.
-- Removing the allergy or the food removes the row.
-- ---------------------------------------------------------------
alter table public.user_allergies add constraint user_allergies_id_user_uq unique (id, user_id);

create table public.user_avoided_foods (
  user_allergy_id bigint not null,
  user_id         uuid   not null references auth.users (id) on delete cascade,
  food_id         bigint not null references public.foods (id) on delete cascade,
  created_at      timestamptz not null default now(),
  primary key (user_allergy_id, food_id),
  foreign key (user_allergy_id, user_id)
    references public.user_allergies (id, user_id) on delete cascade
);

create index user_avoided_foods_user_idx on public.user_avoided_foods (user_id);
create index user_avoided_foods_food_idx on public.user_avoided_foods (food_id);

create or replace function public.check_avoided_food_allergy()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.user_allergies a
    where a.id = new.user_allergy_id and a.other_name is not null
  ) then
    raise exception 'Foods to avoid can only be added to a typed ("Others") allergy';
  end if;
  return new;
end;
$$;

create trigger user_avoided_foods_check_allergy
  before insert or update on public.user_avoided_foods
  for each row execute function public.check_avoided_food_allergy();

-- An "Others" allergy with foods to avoid can't be changed into a listed allergen.
create or replace function public.check_allergy_keeps_avoided_foods()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.other_name is null and exists (
    select 1 from public.user_avoided_foods f where f.user_allergy_id = new.id
  ) then
    raise exception 'Remove the foods to avoid before changing this allergy to a listed one';
  end if;
  return new;
end;
$$;

create trigger user_allergies_check_avoided_foods
  before update on public.user_allergies
  for each row execute function public.check_allergy_keeps_avoided_foods();

revoke execute on function public.check_avoided_food_allergy() from public, anon, authenticated;
revoke execute on function public.check_allergy_keeps_avoided_foods() from public, anon, authenticated;

-- ---------------------------------------------------------------
-- Safety rules
-- ---------------------------------------------------------------
alter table public.food_groups        enable row level security;
alter table public.foods              enable row level security;
alter table public.user_avoided_foods enable row level security;

-- Food list: everyone signed in can read; only the admin can change.
create policy "food_groups: read" on public.food_groups for select to authenticated using (true);
create policy "food_groups: admin write" on public.food_groups for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "foods: read" on public.foods for select to authenticated using (true);
create policy "foods: admin write" on public.foods for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));

-- Foods to avoid: own rows only; admin can read.
create policy "user_avoided_foods: read own or admin" on public.user_avoided_foods for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));
create policy "user_avoided_foods: add own" on public.user_avoided_foods for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "user_avoided_foods: remove own" on public.user_avoided_foods for delete to authenticated
  using (user_id = (select auth.uid()));

revoke all on public.food_groups, public.foods, public.user_avoided_foods from anon, authenticated;
grant select, insert, update, delete on public.food_groups, public.foods to authenticated;
grant select, insert, delete on public.user_avoided_foods to authenticated;
