-- Puts back the 8 starting dishes cleared on 2026-12-23 (a copy of their recipes on that day).
-- Not loaded by itself. A dish that already exists (same English name) is left as it is.
with d (fct_id, grams, name, alt_name) as (values
  ('R011', 100, 'Rice gruel with chicken', 'Arroz caldo'),
  ('R052', 100, 'Pork afritada, canned', 'Apritadang baboy, de lata'),
  ('R077', 100, 'Mung bean soup with shrimp', 'Ginisang munggo na may hipon'),
  ('R051', 100, 'Pork adobo with egg, canned', 'Adobong baboy na may itlog, de lata'),
  ('R012', 100, 'Rice porridge with chocolate & milk', 'Champorado, may gatas'),
  ('R031', 100, 'Beef kare-kare, canned', 'Kare-kareng baka, de lata'),
  ('R005', 100, 'Steamed bun, pork filling', 'Siopao, baboy'),
  ('R097', 100, 'Anchovy fry omelet with malunggay', 'Dulong omelet')
),
ins as (
  insert into public.dishes (name, alt_name, starting_meal)
  select d.name, d.alt_name, true from d
  where not exists (select 1 from public.dishes x where lower(x.name) = lower(d.name))
  returning id, name
)
insert into public.dish_ingredients (dish_id, food_id, grams)
select ins.id, f.id, d.grams
from ins
join d on d.name = ins.name
join public.foods f on f.fct_id = d.fct_id;
