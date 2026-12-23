-- Everyday food search (Allen's plan, 2026-12-23): an everyday layer on top of the FNRI list.
-- FNRI names, IDs and values stay as they are; food already logged never changes.
-- New on foods, all our own settings (they do not mark a food as "FNRI, edited"):
--   everyday_name      the big name users see ("Kanin")
--   everyday_name_en   the small name under it ("White rice, cooked")
--   search_words       what people type, separated by commas; only for finding, never shown
--   is_common          common foods come first
--   more_portions      other sizes besides the usual portion: [{"name": "1 matchbox", "grams": 30}]
--   portion_source     where the usual portion comes from: team, fel (Food Exchange Lists), usda (weight only)
-- The app shows alt_name big and name small, so the search gives the everyday names in those two places.

create function public.portions_ok(p jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select jsonb_typeof(p) = 'array' and jsonb_array_length(p) <= 6 and not exists (
    select 1 from jsonb_array_elements(case when jsonb_typeof(p) = 'array' then p else '[]' end) x
    where case
      when jsonb_typeof(x) <> 'object' then true
      when jsonb_typeof(x -> 'name') is distinct from 'string' or jsonb_typeof(x -> 'grams') is distinct from 'number' then true
      else char_length(trim(x ->> 'name')) not between 1 and 40
        or (x ->> 'grams')::numeric <= 0 or (x ->> 'grams')::numeric > 1000 end);
$$;
revoke execute on function public.portions_ok(jsonb) from public, anon;
grant execute on function public.portions_ok(jsonb) to authenticated;

alter table public.foods
  add column everyday_name    text,
  add column everyday_name_en text,
  add column search_words     text,
  add column is_common        boolean not null default false,
  add column more_portions    jsonb not null default '[]',
  add column portion_source   text,
  add constraint foods_everyday_name    check (char_length(trim(everyday_name)) between 1 and 200),
  add constraint foods_everyday_name_en check (char_length(trim(everyday_name_en)) between 1 and 200),
  add constraint foods_everyday_both    check (everyday_name_en is null or everyday_name is not null),
  add constraint foods_search_words     check (char_length(trim(search_words)) between 1 and 300),
  add constraint foods_more_portions    check (public.portions_ok(more_portions)),
  add constraint foods_portion_source   check (portion_source in ('team', 'fel', 'usda'));

-- What users see: worked out by the database, so every page and every new log uses the same names.
alter table public.foods
  add column shown_name text generated always as (
    case when everyday_name is null then name else coalesce(everyday_name_en, everyday_name) end) stored,
  add column shown_alt_name text generated always as (
    case when everyday_name is null then alt_name when everyday_name_en is not null then everyday_name end) stored;

update public.foods set portion_source = 'team' where portion_grams is not null;

-- A usual portion changed by an admin is the team's own number.
create function public.food_portion_source()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.portion_grams is null then
    new.portion_source := null;
  elsif current_user = 'authenticated' and new.portion_grams is distinct from old.portion_grams then
    new.portion_source := 'team';
  end if;
  return new;
end;
$$;
revoke execute on function public.food_portion_source() from public, anon, authenticated;
create trigger foods_portion_source before update on public.foods
  for each row execute function public.food_portion_source();

-- ---------------------------------------------------------------
-- The users' search. Order: the exact name; then the first part of a name or a search word; in both,
-- common foods first; then the other common foods; then names that start with the text, and the rest.
-- ---------------------------------------------------------------
drop function public.search_foods(text);
create function public.search_foods(p_query text)
returns table (
  id bigint, fct_id text, name text, alt_name text, food_group text,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric,
  contains_allergens text[], may_contain_allergens text[],
  portion_grams numeric, portion_name text, more_portions jsonb, fnri_name text
)
language sql
stable
security invoker
set search_path = ''
as $$
  with q as (
    select replace(replace(replace(regexp_replace(trim(p_query), '\s+', ' ', 'g'), '\', '\\'), '%', '\%'), '_', '\_') as t,
           lower(regexp_replace(trim(p_query), '\s+', ' ', 'g')) as plain
    where char_length(trim(coalesce(p_query, ''))) between 2 and 60
  ),
  w as (
    select array_agg(x) as words from q, unnest(string_to_array(q.t, ' ')) x where x <> ''
  )
  select f.id, f.fct_id, f.shown_name, f.shown_alt_name, f.food_group,
         f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams,
         public.food_allergen_codes(f.id, 'contains'),
         public.food_allergen_codes(f.id, 'may_contain'),
         f.portion_grams, f.portion_name, f.more_portions,
         case when f.fct_id is not null and f.everyday_name is not null then f.name end
  from public.foods f
  cross join q
  cross join w
  cross join lateral (
    select concat_ws(' | ', f.name, f.alt_name, f.everyday_name, f.everyday_name_en, f.search_words) as everything,
           coalesce(f.shown_alt_name, f.shown_name) as big
  ) n
  where f.show_to_users and not exists (
    select 1 from unnest(w.words) x where n.everything not ilike '%' || x || '%'
  )
  order by
    case
      when n.big ilike q.t then 0
      when f.name ilike q.t or f.name ilike q.t || ',%' or f.alt_name ilike q.t or f.alt_name ilike q.t || ',%'
        or n.big ilike q.t || ',%'
        or q.plain = any (regexp_split_to_array(lower(coalesce(f.search_words, '')), '\s*,\s*')) then 1
      else 2
    end,
    f.is_common desc,
    case
      when f.name ilike q.t || '%' or f.alt_name ilike q.t || '%' or n.big ilike q.t || '%' then 1
      when ' ' || regexp_replace(n.everything, '[^[:alnum:]]+', ' ', 'g') ilike '% ' || q.t || '%' then 2
      else 3
    end,
    n.big, f.name, f.id
  limit 30;
$$;
revoke execute on function public.search_foods(text) from public, anon;
grant execute on function public.search_foods(text) to authenticated;

drop function public.recent_foods();
create function public.recent_foods()
returns table (
  id bigint, fct_id text, name text, alt_name text, food_group text,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric,
  contains_allergens text[], may_contain_allergens text[],
  portion_grams numeric, portion_name text, more_portions jsonb, fnri_name text
)
language sql
stable
security invoker
set search_path = ''
as $$
  select f.id, f.fct_id, f.shown_name, f.shown_alt_name, f.food_group,
         f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams,
         public.food_allergen_codes(f.id, 'contains'),
         public.food_allergen_codes(f.id, 'may_contain'),
         f.portion_grams, f.portion_name, f.more_portions,
         case when f.fct_id is not null and f.everyday_name is not null then f.name end
  from (
    select l.food_id, max(l.created_at) as last_at
    from public.food_logs l
    where l.user_id = (select auth.uid()) and l.food_id is not null
    group by l.food_id
    order by last_at desc
    limit 10
  ) r
  join public.foods f on f.id = r.food_id and f.show_to_users
  order by r.last_at desc;
$$;
revoke execute on function public.recent_foods() from public, anon;
grant execute on function public.recent_foods() to authenticated;

-- Foods to avoid (also during sign-up): hidden foods are still found here.
create or replace function public.search_foods_public(p_query text)
returns table (id bigint, name text, alt_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with q as (
    select '%' || replace(replace(replace(trim(p_query), '\', '\\'), '%', '\%'), '_', '\_') || '%' as pattern
    where char_length(trim(coalesce(p_query, ''))) between 2 and 60
  )
  select f.id, f.shown_name, f.shown_alt_name
  from public.foods f, q
  where concat_ws(' | ', f.name, f.alt_name, f.everyday_name, f.everyday_name_en, f.search_words) ilike q.pattern
  order by f.is_common desc, f.shown_name, f.shown_alt_name nulls first, f.id
  limit 30;
$$;

-- ---------------------------------------------------------------
-- The coach: foods named in a question, now also by everyday name and search word; common ones first
-- ---------------------------------------------------------------
drop function public.coach_foods_in_question(text);
create function public.coach_foods_in_question(p_question text)
returns table (
  id bigint, fct_id text, name text, alt_name text,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric,
  contains_allergens text[], may_contain_allergens text[],
  portion_grams numeric, portion_name text
)
language sql
stable
security invoker
set search_path = ''
as $$
  with q as (
    select ' ' || lower(regexp_replace(left(coalesce(p_question, ''), 500), '[^[:alnum:]]+', ' ', 'g')) || ' ' as t
  ),
  phrases as (
    select f.id, p.kind, lower(trim(regexp_replace(p.phrase, '[^[:alnum:]]+', ' ', 'g'))) as phrase
    from public.foods f
    cross join lateral (
      select 1 as kind, split_part(f.shown_alt_name, ',', 1) as phrase
      union all select 1, split_part(f.alt_name, ',', 1)
      union all select 2, split_part(f.shown_name, ',', 1)
      union all select 2, split_part(f.name, ',', 1)
      union all select 1, x from unnest(string_to_array(f.search_words, ',')) x
    ) p
  ),
  m as (   -- the longest name of each food that is in the question
    select distinct on (p.id) p.id, p.kind, p.phrase
    from phrases p, q
    where char_length(p.phrase) >= 3 and position(' ' || p.phrase || ' ' in q.t) > 0
      and p.phrase not in ('protein', 'proteins', 'fat', 'fats', 'carb', 'carbs', 'carbohydrate',
                           'carbohydrates', 'calorie', 'calories', 'kcal', 'fiber', 'sodium', 'energy',
                           'tasty', 'royal', 'street food', 'salad')
    order by p.id, char_length(p.phrase) desc, p.kind
  ),
  r as (
    select m.phrase, f.*,
           row_number() over (partition by m.phrase
                              order by f.is_common desc, f.show_to_users desc, m.kind, (f.cup_grams is not null) desc,
                                       char_length(f.name), f.id) as rn
    from m join public.foods f on f.id = m.id
  )
  select r.id, r.fct_id, r.shown_name, r.shown_alt_name,
         r.energy_kcal, r.protein_g, r.fat_g, r.carbs_g, r.fiber_g, r.sugars_g, r.sodium_mg, r.cup_grams,
         public.food_allergen_codes(r.id, 'contains'),
         public.food_allergen_codes(r.id, 'may_contain'),
         r.portion_grams, r.portion_name
  from r
  where r.rn <= 2
  order by char_length(r.phrase) desc, r.phrase, r.rn
  limit 6;
$$;
revoke execute on function public.coach_foods_in_question(text) from public, anon;
grant execute on function public.coach_foods_in_question(text) to authenticated;

-- ---------------------------------------------------------------
-- A new log copies the names users see (values as before). Old logs are not touched.
-- ---------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.food_log_snapshot()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  food_changed boolean;
  is_dish      boolean;
  first_day    date;
begin
  if new.logged_date > public.ph_today() then
    raise exception 'Cannot log food for a future date';
  end if;

  -- Meal (step 2.7e): required on new logs; once set it cannot be taken away.
  if tg_op = 'INSERT' and new.meal is null then
    raise exception 'Pick a meal: breakfast, lunch, dinner or snack';
  end if;
  if tg_op = 'UPDATE' and old.meal is not null and new.meal is null then
    raise exception 'Pick a meal: breakfast, lunch, dinner or snack';
  end if;

  -- Time eaten (step 2.7e): now if not sent; never later than now.
  if new.eaten_time is null then
    new.eaten_time := date_trunc('minute', now() at time zone 'Asia/Manila')::time(0);
  end if;
  new.eaten_time := date_trunc('minute', current_date + new.eaten_time)::time(0);
  if (tg_op = 'INSERT' or new.logged_date is distinct from old.logged_date
      or new.eaten_time is distinct from old.eaten_time)
     and new.logged_date + new.eaten_time > (now() at time zone 'Asia/Manila') + interval '2 minutes' then
    raise exception 'Cannot log food for a later time';
  end if;

  if tg_op = 'INSERT' or new.logged_date is distinct from old.logged_date then
    select (p.created_at at time zone 'Asia/Manila')::date into first_day
    from public.profiles p where p.id = new.user_id;
    if first_day is not null and new.logged_date < first_day then
      raise exception 'Cannot log food before the day you signed up';
    end if;
  end if;

  -- A new log names exactly one: a food or a dish.
  if tg_op = 'INSERT' then
    if new.food_id is null and new.dish_id is null then
      raise exception 'Pick a food to log';
    end if;
    if new.food_id is not null and new.dish_id is not null then
      raise exception 'Log a food or a dish, not both';
    end if;
  end if;

  -- A dish log (now, or from before the dish was deleted) is counted in servings.
  is_dish := new.dish_id is not null or new.serving_grams_used is not null;

  if is_dish then
    if new.cups is not null then
      raise exception 'A dish is logged in servings, not cups';
    end if;
    if new.servings is null then
      raise exception 'Enter how many servings';
    end if;
    if tg_op = 'INSERT' then
      -- copy the dish's name and values as of today
      select d.name, d.alt_name, v.kcal_per_100, v.protein_per_100, v.fat_per_100, v.carbs_per_100,
             v.fiber_per_100, v.sugars_per_100, v.sodium_per_100, v.serving_grams
        into new.food_name, new.food_alt_name, new.kcal_per_100, new.protein_per_100, new.fat_per_100,
             new.carbs_per_100, new.fiber_per_100, new.sugars_per_100, new.sodium_per_100, new.serving_grams_used
      from public.dishes d
      cross join lateral public.dish_values(d.id) v
      where d.id = new.dish_id;
      if not found then
        raise exception 'Dish not found';
      end if;
      new.cup_grams_used := null;
    end if;
    -- formula 6 on the saved serving: grams = servings x grams of one serving
    new.grams := new.servings * new.serving_grams_used;
    return new;
  end if;

  if new.servings is not null then
    raise exception 'Servings are only for dishes; enter grams';
  end if;

  -- New log, or a different food: copy that food's values now.
  -- (food_id becoming empty because the food was deleted keeps the old copies.)
  food_changed := new.food_id is not null and (tg_op = 'INSERT' or new.food_id is distinct from old.food_id);
  if food_changed then
    select f.shown_name, f.shown_alt_name, f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g, f.fiber_g, f.sugars_g, f.sodium_mg, f.cup_grams
      into new.food_name, new.food_alt_name, new.kcal_per_100, new.protein_per_100, new.fat_per_100,
           new.carbs_per_100, new.fiber_per_100, new.sugars_per_100, new.sodium_per_100, new.cup_grams_used
    from public.foods f where f.id = new.food_id;
    if not found then
      raise exception 'Food not found';
    end if;
  end if;

  if new.cups is not null then
    if tg_op = 'INSERT' or food_changed or new.cups is distinct from old.cups then
      -- entered in cups: work out the grams (formula 8)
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
$function$;
-- ---------------------------------------------------------------
-- Web Admin: list and save, with the new columns. A page opened before this change does not send them
-- and leaves them as they are.
-- ---------------------------------------------------------------
drop function public.admin_list_foods(text, text, text, text, bigint, int, int, boolean);
create function public.admin_list_foods(
  p_search   text default null,
  p_group    text default null,
  p_allergen text default null,   -- an allergen code (Contains or May contain), or 'none' = no tags
  p_source   text default null,   -- fnri / edited / added
  p_id       bigint default null, -- one food (its page)
  p_limit    int default 10,
  p_offset   int default 0,
  p_shown    boolean default null, -- true = shown to users, false = hidden
  p_common   boolean default null  -- true = common foods only
)
returns table (
  id bigint, fct_id text, name text, alt_name text, food_group text, edible_portion_pct numeric,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric,
  fnri_edited boolean, added_by_name text, updated_at timestamptz,
  portion_grams numeric, portion_name text, show_to_users boolean,
  everyday_name text, everyday_name_en text, search_words text, is_common boolean,
  more_portions jsonb, portion_source text,
  contains_allergens text[], may_contain_allergens text[], total bigint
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
  with hits as (
    select f.*, lower(f.name) as n, lower(coalesce(f.alt_name, '')) as a, lower(coalesce(f.everyday_name, '')) as e, count(*) over () as found_total
    from public.foods f
    where (p_id is null or f.id = p_id)
      and (p_group is null or f.food_group = p_group)
      and (p_shown is null or f.show_to_users = p_shown)
      and (p_common is null or f.is_common = p_common)
      and (p_source is null
           or (p_source = 'fnri'   and f.fct_id is not null and not f.fnri_edited)
           or (p_source = 'edited' and f.fct_id is not null and f.fnri_edited)
           or (p_source = 'added'  and f.fct_id is null))
      and (p_allergen is null
           or (p_allergen = 'none' and not exists (select 1 from public.food_allergens t where t.food_id = f.id))
           or exists (select 1 from public.food_allergens t where t.food_id = f.id and t.allergen = p_allergen))
      and not exists (
        select 1 from regexp_split_to_table(q, ' ') w
        where w <> '' and strpos(lower(concat_ws(' ', f.name, f.alt_name, f.fct_id, f.everyday_name, f.everyday_name_en, f.search_words)), w) = 0)
  ),
  one_page as (
    select x.*, case
        when q = '' then 0
        when lower(x.fct_id) = q or x.n = q or x.a = q or x.e = q or starts_with(x.n, q || ',') or starts_with(x.a, q || ',') then 0
        when starts_with(x.n, q) or starts_with(x.a, q) then 1
        when strpos(' ' || regexp_replace(x.n || ' ' || x.a, '[^[:alnum:]]+', ' ', 'g'), ' ' || q) > 0 then 2
        else 3 end as rank
    from hits x
    order by rank, x.n, x.a, x.id
    limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0)
  )
  select x.id, x.fct_id, x.name, x.alt_name, x.food_group, x.edible_portion_pct,
         x.energy_kcal, x.protein_g, x.fat_g, x.carbs_g, x.fiber_g, x.sugars_g, x.sodium_mg, x.cup_grams,
         x.fnri_edited, case when p.id is not null then coalesce(nullif(concat_ws(' ', p.first_name, p.last_name), ''), 'admin') end, x.updated_at,
         x.portion_grams, x.portion_name, x.show_to_users,
         x.everyday_name, x.everyday_name_en, x.search_words, x.is_common, x.more_portions, x.portion_source,
         public.food_allergen_codes(x.id, 'contains'), public.food_allergen_codes(x.id, 'may_contain'),
         x.found_total
  from one_page x left join public.profiles p on p.id = x.added_by
  order by x.rank, x.n, x.a, x.id;
end;
$$;
revoke execute on function public.admin_list_foods(text, text, text, text, bigint, int, int, boolean, boolean) from public, anon;
grant execute on function public.admin_list_foods(text, text, text, text, bigint, int, int, boolean, boolean) to authenticated;

create or replace function public.admin_save_food(
  p_id          bigint,
  p_updated_at  timestamptz,
  p_food        jsonb,
  p_contains    text[],
  p_may_contain text[]
)
returns bigint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v   record;
  now_at timestamptz;
  v_id bigint := p_id;
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;

  select trim(coalesce(j.name, '')) as name, nullif(trim(coalesce(j.alt_name, '')), '') as alt_name,
         j.food_group, j.edible_portion_pct, j.energy_kcal, j.protein_g, j.fat_g, j.carbs_g,
         j.fiber_g, j.sugars_g, j.sodium_mg,
         j.portion_grams, nullif(trim(coalesce(j.portion_name, '')), '') as portion_name,
         coalesce(j.show_to_users, true) as show_to_users,
         nullif(trim(coalesce(j.everyday_name, '')), '') as everyday_name,
         nullif(trim(coalesce(j.everyday_name_en, '')), '') as everyday_name_en,
         nullif(trim(coalesce(j.search_words, '')), '') as search_words,
         coalesce(j.is_common, false) as is_common, coalesce(j.more_portions, '[]') as more_portions
    into v
  from jsonb_to_record(p_food) as j(
    name text, alt_name text, food_group text, edible_portion_pct numeric, energy_kcal numeric,
    protein_g numeric, fat_g numeric, carbs_g numeric, fiber_g numeric, sugars_g numeric, sodium_mg numeric,
    portion_grams numeric, portion_name text, show_to_users boolean,
    everyday_name text, everyday_name_en text, search_words text, is_common boolean, more_portions jsonb);

  if p_id is null then
    insert into public.foods (name, alt_name, food_group, edible_portion_pct, energy_kcal, protein_g, fat_g,
                              carbs_g, fiber_g, sugars_g, sodium_mg, portion_grams, portion_name, show_to_users,
                              everyday_name, everyday_name_en, search_words, is_common, more_portions, portion_source)
    values (v.name, v.alt_name, v.food_group, v.edible_portion_pct, v.energy_kcal, v.protein_g, v.fat_g,
            v.carbs_g, v.fiber_g, v.sugars_g, v.sodium_mg, v.portion_grams, v.portion_name, v.show_to_users,
            v.everyday_name, v.everyday_name_en, v.search_words, v.is_common, v.more_portions,
            case when v.portion_grams is not null then 'team' end)
    returning id into v_id;
  else
    select f.updated_at into now_at from public.foods f where f.id = p_id for update;
    if not found then
      raise exception 'This food no longer exists' using errcode = 'P0002', hint = 'gone';
    end if;
    if p_updated_at is distinct from now_at then
      raise exception 'Someone else changed this food' using errcode = 'P0001', hint = 'changed';
    end if;
    update public.foods f
    set name = v.name, alt_name = v.alt_name, food_group = v.food_group,
        edible_portion_pct = v.edible_portion_pct, energy_kcal = v.energy_kcal, protein_g = v.protein_g,
        fat_g = v.fat_g, carbs_g = v.carbs_g, fiber_g = v.fiber_g, sugars_g = v.sugars_g, sodium_mg = v.sodium_mg,
        portion_grams = case when p_food ? 'portion_grams' then v.portion_grams else f.portion_grams end,
        portion_name  = case when p_food ? 'portion_name' then v.portion_name else f.portion_name end,
        show_to_users = case when p_food ? 'show_to_users' then v.show_to_users else f.show_to_users end,
        everyday_name = case when p_food ? 'everyday_name' then v.everyday_name else f.everyday_name end,
        everyday_name_en = case when p_food ? 'everyday_name_en' then v.everyday_name_en else f.everyday_name_en end,
        search_words = case when p_food ? 'search_words' then v.search_words else f.search_words end,
        is_common = case when p_food ? 'is_common' then v.is_common else f.is_common end,
        more_portions = case when p_food ? 'more_portions' then v.more_portions else f.more_portions end
    where f.id = p_id;
  end if;

  delete from public.food_allergens t where t.food_id = v_id;
  insert into public.food_allergens (food_id, allergen, certainty)
  select v_id, c, 'contains' from unnest(coalesce(p_contains, '{}')) c
  union all
  select v_id, c, 'may_contain' from unnest(coalesce(p_may_contain, '{}')) c;
  return v_id;
end;
$$;

