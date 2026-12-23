-- The AI coach suggests meals from our food list (Allen, 2026-12-23). It replaces Recommended Meals:
-- the group makes no dishes any more. Gemini only picks foods and how many portions; the "coach"
-- function checks every pick against this list and works out the numbers (formula 6).
-- The dish tables and functions stay as they are.

-- ---------------------------------------------------------------
-- 1) The safe list: common foods users can see, with a usual portion, without the user's allergies
--    ("Contains" and "May contain"), their foods to avoid, and foods whose name or search words have an
--    allergy they typed under "Others" (compared like in recommended_dishes()).
--    Left out by food group: K fats and oils, M sugars and sweets, N condiments (not a meal by themselves).
-- ---------------------------------------------------------------
create function public.coach_meal_foods()
returns table (
  id bigint, name text, alt_name text,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  portion_grams numeric, portion_name text, in_cups boolean
)
language sql
stable
security invoker
set search_path = ''
as $$
  select f.id, f.shown_name, f.shown_alt_name,
         f.energy_kcal, f.protein_g, f.fat_g, f.carbs_g,
         coalesce(f.cup_grams, f.portion_grams),
         case when f.cup_grams is not null then '1 cup' else coalesce(f.portion_name, '1 portion') end,
         f.cup_grams is not null
  from public.foods f
  where f.is_common and f.show_to_users
    and coalesce(f.cup_grams, f.portion_grams) > 0
    and f.food_group not in ('K', 'M', 'N')
    and not exists (
          select 1 from public.user_allergies u
          where u.user_id = (select auth.uid())
            and u.allergen = any (public.food_allergen_codes(f.id, 'contains')
                                  || public.food_allergen_codes(f.id, 'may_contain')))
    and not exists (
          select 1 from public.user_avoided_foods x
          where x.user_id = (select auth.uid()) and x.food_id = f.id)
    and not exists (
          select 1
          from public.user_allergies u
          cross join lateral regexp_split_to_table(lower(u.other_name), '\s*([,;/&]|\mand\M|\mat\M)\s*') part
          cross join lateral (select regexp_replace(trim(part), '(..)s$', '\1') as word) w
          where u.user_id = (select auth.uid()) and char_length(w.word) >= 2
            and strpos(lower(concat_ws(' ', f.name, f.alt_name, f.shown_name, f.shown_alt_name, f.search_words)),
                       w.word) > 0)
  order by f.food_group, f.id;
$$;
revoke execute on function public.coach_meal_foods() from public, anon;
grant execute on function public.coach_meal_foods() to authenticated;

-- ---------------------------------------------------------------
-- 2) The meals shown with an answer, kept with the chat. Empty for normal answers.
-- ---------------------------------------------------------------
alter table public.coach_messages
  add column meals jsonb,
  add constraint coach_messages_meals check (
    meals is null
    or (role = 'coach' and jsonb_typeof(meals) = 'array' and pg_column_size(meals) <= 20000));

drop function public.coach_save_exchange(bigint, text, text, text);
create function public.coach_save_exchange(
  p_chat_id bigint, p_title text, p_question text, p_reply text, p_meals jsonb default null)
returns bigint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_chat bigint;
begin
  if p_chat_id is not null then
    update public.coach_chats set last_message_at = clock_timestamp()
    where id = p_chat_id and user_id = (select auth.uid())
    returning id into v_chat;
  end if;
  if v_chat is null then
    insert into public.coach_chats (title, last_message_at)
    values (coalesce(nullif(btrim(left(btrim(p_title), 60)), ''), 'New chat'), clock_timestamp())
    returning id into v_chat;
  end if;
  insert into public.coach_messages (chat_id, role, body)
  values (v_chat, 'user', left(p_question, 8000));
  insert into public.coach_messages (chat_id, role, body, meals)
  values (v_chat, 'coach', left(p_reply, 8000), p_meals);
  return v_chat;
end;
$$;
revoke execute on function public.coach_save_exchange(bigint, text, text, text, jsonb) from public, anon;
grant execute on function public.coach_save_exchange(bigint, text, text, text, jsonb) to authenticated;

-- ---------------------------------------------------------------
-- 3) The coach's note about meals. Only the first text is changed; one an admin rewrote stays.
-- ---------------------------------------------------------------
update public.rag_documents
set title = 'Meal ideas from the coach',
    body = 'For meal ideas (ulam, what to eat, ano pwede kainin), ask the AI coach. It combines common foods from the food list, without your allergies (Contains or May contain) and the foods you avoid. Each meal fits your calories left today, and meals with more of the nutrient you are furthest behind on (protein, carbs or fat) come first. Log This Meal adds its foods to your Food Log.',
    source = 'FitAssist SPEC 8'
where name = 'recommended-meals'
  and body like 'Recommended meals (ulam, meal ideas) are dishes made by the admin from FNRI foods.%';
