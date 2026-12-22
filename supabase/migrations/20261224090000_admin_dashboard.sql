-- Step 3.7: Web Admin, Dashboard and Admin Profile (Allen's choices, 2026-12-22).
-- 1) app_totals.meals_logged: how many foods and dishes were ever logged. Only goes up, also when a log or an
--    account is deleted. Only a number: no user, food or date is kept with it.
-- 2) admin_dashboard(): the Dashboard's numbers. Only totals, no input, admins only.
-- 3) is_admin(): a login that was ended (password or email changed in another browser) has no admin power
--    any more, at once. Before, its key kept working until it ran out (up to about an hour).

-- ---------------------------------------------------------------
-- 1) Meals logged
-- ---------------------------------------------------------------
create table public.app_totals (
  id           boolean primary key default true check (id),   -- one row only
  meals_logged bigint not null default 0 check (meals_logged >= 0)
);
alter table public.app_totals enable row level security;
create policy "app_totals: read admin" on public.app_totals for select to authenticated
  using ((select public.is_admin()));
revoke all on public.app_totals from anon, authenticated;
grant select on public.app_totals to authenticated;   -- the rule above lets only admins see the row

create function public.count_meal_logged()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.app_totals set meals_logged = meals_logged + 1 where id;
  return null;
end;
$$;
revoke execute on function public.count_meal_logged() from public, anon, authenticated;

-- In one block, so nobody can log between counting the logs that exist now and switching the counter on.
do $$
begin
  lock table public.food_logs in share row exclusive mode;
  insert into public.app_totals (meals_logged) select count(*) from public.food_logs;
  create trigger food_logs_count_meal after insert on public.food_logs
    for each row execute function public.count_meal_logged();
end;
$$;

-- ---------------------------------------------------------------
-- 2) The Dashboard's numbers
-- Runs with the admin's own rights: it can count only what an admin may read, so not food logs or workouts.
-- Users = normal accounts, the same ones as the Users page. "No answer" = no sex or birthdate yet.
-- ---------------------------------------------------------------
create function public.admin_dashboard()
returns table (
  users bigint, male bigint, female bigint, sex_unknown bigint,
  age_18_25 bigint, age_26_up bigint, age_unknown bigint,
  meals_logged bigint, exercises bigint, routines bigint, foods bigint, dishes bigint, notes bigint
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  return query
  with people as (
    select p.sex, extract(year from age(public.ph_today(), p.birthdate))::int as years
    from public.profiles p join public.user_roles r on r.user_id = p.id
    where r.role = 'client'
  )
  select count(*), count(*) filter (where x.sex = 'male'), count(*) filter (where x.sex = 'female'),
         count(*) filter (where x.sex is null),
         count(*) filter (where x.years between 18 and 25), count(*) filter (where x.years >= 26),
         count(*) filter (where x.years is null),
         (select t.meals_logged from public.app_totals t),
         (select count(*) from public.exercises), (select count(*) from public.routines),
         (select count(*) from public.foods), (select count(*) from public.dishes),
         (select count(*) from public.rag_documents)
  from people x;
end;
$$;
revoke execute on function public.admin_dashboard() from public, anon;
grant  execute on function public.admin_dashboard() to authenticated;

-- ---------------------------------------------------------------
-- 3) Only a login that still exists counts as an admin
-- Every real sign-in carries its login's id (session_id), signed by the server, so it cannot be left out.
-- (The check files act as pretend users without one.)
-- ---------------------------------------------------------------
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
  ) and (
    (select auth.jwt() ->> 'session_id') is null
    or exists (
      select 1 from auth.sessions s
      where s.id = (select (auth.jwt() ->> 'session_id')::uuid) and s.user_id = (select auth.uid())
    )
  );
$$;
