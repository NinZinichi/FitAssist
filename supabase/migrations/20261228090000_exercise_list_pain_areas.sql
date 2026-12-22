-- Tweak 6 (Allen, 2026-12-22): the Exercises list on the Web Admin shows which pain areas an exercise is
-- filtered for (removed or replaced), and can be filtered by one of them.
-- Only the list function changes: a new answer column (pain_areas) and a new filter (p_pain_area).

drop function public.admin_list_exercises(text, text, text, boolean, boolean, bigint, int, int, text);

create function public.admin_list_exercises(
  p_search    text default null,
  p_equipment text default null,   -- its equipment, '1' or '2' (dumbbells), 'no_dumbbell'
  p_muscle    text default null,   -- a muscle group it has in a routine
  p_used      boolean default null,
  p_safety    boolean default null, -- has at least one safety rule
  p_id        bigint default null,
  p_limit     int default 10,
  p_offset    int default 0,
  p_body_part text default null,
  p_pain_area text default null    -- removed or replaced for this pain area
)
returns table (
  id bigint, name text, equipment text, body_part text, target_muscle text, dumbbell_count smallint,
  muscle_groups text[], routine_count bigint, rule_count bigint, pain_areas text[],
  added_by_name text, updated_at timestamptz, total bigint
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  q text := lower(regexp_replace(trim(coalesce(p_search, '')), '\s+', ' ', 'g'));
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  return query
  with rows as (
    select e.*, lower(e.name) as n,
           coalesce((select array_agg(distinct x.muscle_group order by x.muscle_group)
                     from public.routine_exercises x where x.exercise_id = e.id), '{}') as groups,
           (select count(*) from public.routine_exercises x where x.exercise_id = e.id) as routines,
           (select count(*) from public.pain_rules k where k.exercise_id = e.id) as rules,
           coalesce((select array_agg(k.pain_area order by a.sort_order)
                     from public.pain_rules k join public.pain_areas a on a.code = k.pain_area
                     where k.exercise_id = e.id and k.action <> 'allow'), '{}') as pains
    from public.exercises e
  )
  select h.id, h.name, h.equipment, h.body_part, h.target_muscle, h.dumbbell_count, h.groups, h.routines, h.rules, h.pains,
         case when h.starting_one then 'admin'
              when p.id is not null then coalesce(nullif(concat_ws(' ', p.first_name, p.last_name), ''), 'admin') end,
         h.updated_at, count(*) over ()
  from rows h
  left join public.profiles p on p.id = h.added_by
  where (p_id is null or h.id = p_id)
    and (p_equipment is null or p_equipment in (h.equipment, h.dumbbell_count::text)
         or (p_equipment = 'no_dumbbell' and not h.uses_dumbbell))
    and (p_body_part is null or p_body_part = h.body_part)
    and (p_pain_area is null or p_pain_area = any (h.pains))
    and (p_muscle is null or p_muscle = any (h.groups))
    and (p_used is null or p_used = (h.routines > 0))
    and (p_safety is null or p_safety = (h.rules > 0))
    and not exists (select 1 from regexp_split_to_table(q, ' ') w where w <> '' and strpos(h.n, w) = 0)
  order by case when q = '' or h.n = q then 0 when starts_with(h.n, q) then 1 else 2 end, h.n, h.id
  limit least(greatest(p_limit, 1), 100) offset greatest(p_offset, 0);
end;
$$;

revoke execute on function public.admin_list_exercises(text, text, text, boolean, boolean, bigint, int, int, text, text) from public, anon;
grant execute on function public.admin_list_exercises(text, text, text, boolean, boolean, bigint, int, int, text, text) to authenticated;
