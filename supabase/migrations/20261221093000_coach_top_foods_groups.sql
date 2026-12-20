-- Step 2.9: the coach's single-food ideas come only from everyday food groups.
-- Found while building: ranked by grams per 100 g, the top "carbs" foods were plain sugar and the top
-- "protein" food was gelatin powder. Left out now: K Fats and Oils, M Sugar, Syrup and Confectionery,
-- N Condiments and Spices, P Alcoholic Beverages, Q Non-Alcoholic Beverages, S Baby Foods, T Miscellaneous.
-- Kept: A cereals, B starchy roots, C nuts / dried beans / seeds, D vegetables, E fruits, F meat,
-- G fish and shellfish, H eggs, J milk, R mixed dishes. (Can be refined later.)

create or replace function public.coach_top_foods(p_nutrient text, p_max_kcal numeric default null)
returns table (
  id bigint, fct_id text, name text, alt_name text,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric
)
language sql
stable
security invoker
set search_path = ''
as $$
  select f.id, f.fct_id, f.name, f.alt_name, f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g
  from public.foods f
  where p_nutrient in ('protein', 'carbs', 'fat')
    and f.food_group in ('A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'J', 'R')
    and (p_max_kcal is null or f.energy_kcal <= p_max_kcal)
    and not exists (
          select 1
          from public.food_allergens a
          join public.user_allergies u on u.allergen = a.allergen
          where a.food_id = f.id and u.user_id = (select auth.uid()))
    and not exists (
          select 1 from public.user_avoided_foods x
          where x.food_id = f.id and x.user_id = (select auth.uid()))
  order by case p_nutrient when 'protein' then f.protein_g
                           when 'carbs'   then f.carbs_g
                           when 'fat'     then f.fat_g end desc nulls last,
           f.fct_id
  limit 5;
$$;
