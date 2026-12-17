-- Rice in cups (decided by Allen 2026-12-17, team number, to be confirmed by the dietitian):
-- 1 cup of normal white rice (A020 "Rice, well-milled, boiled") = 200 kcal.
-- Cup grams = 200 × 100 ÷ kcal per 100 g = 20000 ÷ 129 = 155.04 g (SPEC 6b formula 8).
-- Other rice types are logged in grams with their own FCT values.

-- 1) The cup weight for A020 (rounded to 2 decimals: 155.04 g × 1.29 = 200.0 kcal)
update public.foods
set cup_grams = round(200 * 100 / energy_kcal, 2)
where fct_id = 'A020';

-- 2) Food logs can be entered in cups for a food that has a cup weight.
--    grams = cups × cup grams (the cup weight is copied with the other values).
alter table public.food_logs
  add column cups           numeric check (cups > 0 and cups <= 20),
  add column cup_grams_used numeric;

create or replace function public.food_log_snapshot()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  food_changed boolean;
begin
  if new.logged_date > public.ph_today() then
    raise exception 'Cannot log food for a future date';
  end if;

  if tg_op = 'INSERT' and new.food_id is null then
    raise exception 'Pick a food to log';
  end if;

  -- New log, or the user picked a different food: copy that food's values now.
  -- (food_id becoming empty because the food was deleted keeps the old copies.)
  food_changed := new.food_id is not null and (tg_op = 'INSERT' or new.food_id is distinct from old.food_id);
  if food_changed then
    select f.name, f.alt_name, f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams
      into new.food_name, new.food_alt_name, new.kcal_per_100, new.protein_per_100, new.fat_per_100,
           new.carbs_per_100, new.fiber_per_100, new.sugars_per_100, new.sodium_per_100, new.cup_grams_used
    from public.foods f where f.id = new.food_id;
    if not found then
      raise exception 'Food not found';
    end if;
  end if;

  if new.cups is not null then
    if tg_op = 'INSERT' or food_changed or new.cups is distinct from old.cups then
      -- entered in cups: work out the grams
      if new.cup_grams_used is null then
        raise exception 'This food cannot be logged in cups; enter grams';
      end if;
      new.grams := new.cups * new.cup_grams_used;
    elsif new.grams is distinct from old.grams then
      -- the user changed the grams instead: the log is now in grams
      new.cups := null;
    end if;
  end if;
  return new;
end;
$$;

revoke execute on function public.food_log_snapshot() from public, anon, authenticated;

-- Users may send cups (instead of grams); the cup weight is copied by the database.
grant insert (cups) on public.food_logs to authenticated;
grant update (cups) on public.food_logs to authenticated;
