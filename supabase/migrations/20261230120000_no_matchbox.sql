-- No more "matchbox" (Allen, 2026-12-23). Cooked meat and fish keep 1 serving = 90 g; only the words
-- "(3 matchboxes)" and the extra size "1 matchbox = 30 g" go away. Food already logged is not touched.
update public.foods
set portion_name = '1 serving'
where portion_name in ('1 serving (3 matchboxes)', '3 matchboxes');

update public.foods
set more_portions = coalesce(
  (select jsonb_agg(p) from jsonb_array_elements(more_portions) p where p ->> 'name' not ilike '%matchbox%'), '[]')
where more_portions::text ilike '%matchbox%';
