-- Step 2.9: the AI coach (Allen's choices, 2026-12-21; SPEC section 8).
--   rag_documents          the notes the coach may quote (RAG). One row = one short note.
--                          Signed-in users can read them (like foods and dishes); only the admin changes them
--                          (Web Admin "RAG Documents" page later; until then by database command).
--   search_rag_documents   keyword (full-text) search: the 3 notes sharing the most words with a question.
--   coach_usage            questions asked per user per Philippine day (a count only: no question or answer text).
--   coach_count_question   adds 1 to the caller's count for today (only the database can change the count).
--   coach_foods_in_question  FNRI foods named in a question ("tuyo", "rice"), with their real values.
--   coach_top_foods        the 5 FNRI foods with the most protein / carbs / fat per 100 g that fit the
--                          calories left and have none of the caller's allergies or foods to avoid.
-- No chat history: questions and answers are never saved.

-- ---------------------------------------------------------------
-- 1) The notes
-- ---------------------------------------------------------------
create table public.rag_documents (
  id         bigint generated always as identity primary key,
  -- the note's name tag, e.g. 'protein-per-goal'; never changes, so loading the notes again
  -- updates the same note instead of adding a copy
  name       text not null unique check (name ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(name) <= 60),
  title      text not null check (char_length(trim(title)) between 1 and 120),
  body       text not null check (char_length(trim(body)) between 1 and 2000),
  source     text not null check (char_length(trim(source)) between 1 and 200),
  active     boolean not null default true,     -- off = kept but never used
  -- hidden word list for the search, made by the database from the title and the note
  words      tsvector generated always as (to_tsvector('simple', title || ' ' || body)) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index rag_documents_words_idx on public.rag_documents using gin (words);

create trigger rag_documents_set_updated_at
  before update on public.rag_documents
  for each row execute function public.set_updated_at();

alter table public.rag_documents enable row level security;
create policy "rag_documents: read" on public.rag_documents for select to authenticated using (true);
create policy "rag_documents: admin write" on public.rag_documents for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
revoke all on public.rag_documents from anon, authenticated;
grant select, insert, update, delete on public.rag_documents to authenticated;

-- ---------------------------------------------------------------
-- 2) Keyword search: cut the question into words, drop very common ones,
--    and return the 3 active notes that share the most words with it.
-- ---------------------------------------------------------------
create or replace function public.search_rag_documents(p_question text)
returns table (name text, title text, body text, source text)
language sql
stable
security invoker
set search_path = ''
as $$
  with w as (
    select distinct x
    from regexp_split_to_table(lower(left(coalesce(p_question, ''), 500)), '[^[:alnum:]]+') x
    where char_length(x) >= 3
      and x not in (
        -- English
        'the', 'and', 'for', 'how', 'can', 'what', 'much', 'many', 'should', 'does', 'did', 'you', 'your',
        'mine', 'with', 'this', 'that', 'there', 'have', 'has', 'are', 'was', 'were', 'will', 'would',
        'could', 'about', 'from', 'into', 'any', 'but', 'not', 'get', 'need', 'want', 'today', 'please',
        'its', 'who', 'why', 'when', 'which', 'some', 'more', 'than', 'then', 'also', 'just', 'like',
        -- Tagalog
        'ang', 'mga', 'ako', 'ano', 'paano', 'pwede', 'puwede', 'kung', 'para', 'yung', 'ito', 'iyan',
        'lang', 'din', 'rin', 'naman', 'siya', 'ikaw', 'nang', 'may', 'wala', 'meron', 'gusto', 'kailangan',
        'ngayon', 'ilan', 'gaano', 'bakit', 'kasi', 'pero', 'tapos', 'dapat', 'akin', 'ninyo', 'natin')
  ),
  q as (
    select to_tsquery('simple', string_agg(x, ' | ')) as query from w having count(*) > 0
  )
  select d.name, d.title, d.body, d.source
  from public.rag_documents d, q
  where d.active and d.words @@ q.query
  order by ts_rank(d.words, q.query) desc, d.name
  limit 3;
$$;

revoke execute on function public.search_rag_documents(text) from public, anon;
grant execute on function public.search_rag_documents(text) to authenticated;

-- ---------------------------------------------------------------
-- 3) Questions per user per day (the limit itself is in the coach Edge Function)
-- ---------------------------------------------------------------
create table public.coach_usage (
  user_id    uuid     not null references auth.users (id) on delete cascade,
  usage_date date     not null,                       -- Philippine date
  questions  smallint not null default 0 check (questions >= 0),
  primary key (user_id, usage_date)
);

alter table public.coach_usage enable row level security;
create policy "coach_usage: read own or admin" on public.coach_usage for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));
revoke all on public.coach_usage from anon, authenticated;
grant select on public.coach_usage to authenticated;   -- users cannot change the count themselves

-- Adds 1 to the caller's questions for today and returns the new count.
-- Runs with the database's rights because users cannot write to coach_usage; it only ever
-- touches the caller's own row.
create or replace function public.coach_count_question()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  n integer;
begin
  if (select auth.uid()) is null then
    raise exception 'Sign in first';
  end if;
  insert into public.coach_usage (user_id, usage_date, questions)
  values ((select auth.uid()), public.ph_today(), 1)
  on conflict (user_id, usage_date) do update set questions = public.coach_usage.questions + 1
  returning questions into n;
  return n;
end;
$$;

revoke execute on function public.coach_count_question() from public, anon;
grant execute on function public.coach_count_question() to authenticated;

-- ---------------------------------------------------------------
-- 4) FNRI foods named in a question. A food is named when the first part of its English name
--    ("Rice" in "Rice, well-milled, boiled") or of its Filipino name ("Tuyo") is a whole word or
--    phrase in the question. At most 2 foods per name found (rice A020, with its cup value, first),
--    6 in all. Nutrient words are not food names here ("fat loss" must not find "Fat, pork").
-- ---------------------------------------------------------------
create or replace function public.coach_foods_in_question(p_question text)
returns table (
  id bigint, fct_id text, name text, alt_name text,
  energy_kcal numeric, protein_g numeric, fat_g numeric, carbs_g numeric,
  fiber_g numeric, sugars_g numeric, sodium_mg numeric, cup_grams numeric,
  contains_allergens text[], may_contain_allergens text[]
)
language sql
stable
security invoker
set search_path = ''
as $$
  with q as (
    select ' ' || lower(regexp_replace(left(coalesce(p_question, ''), 500), '[^[:alnum:]]+', ' ', 'g')) || ' ' as t
  ),
  c as (
    select f.*,
           lower(trim(regexp_replace(split_part(f.name, ',', 1), '[^[:alnum:]]+', ' ', 'g'))) as n1,
           lower(trim(regexp_replace(split_part(coalesce(f.alt_name, ''), ',', 1), '[^[:alnum:]]+', ' ', 'g'))) as a1
    from public.foods f
  ),
  m as (
    select c.*,
           case when char_length(c.a1) >= 3 and position(' ' || c.a1 || ' ' in q.t) > 0 then c.a1
                when char_length(c.n1) >= 3 and position(' ' || c.n1 || ' ' in q.t) > 0 then c.n1 end as phrase
    from c, q
  ),
  r as (
    select m.*,
           row_number() over (partition by m.phrase
                              order by (m.a1 = m.phrase) desc, (m.cup_grams is not null) desc,
                                       char_length(m.name), m.id) as rn
    from m
    where m.phrase is not null
      and m.phrase not in ('protein', 'proteins', 'fat', 'fats', 'carb', 'carbs', 'carbohydrate',
                           'carbohydrates', 'calorie', 'calories', 'kcal', 'fiber', 'sodium', 'energy')
  )
  select r.id, r.fct_id, r.name, r.alt_name,
         r.energy_kcal, r.protein_g, r.fat_g, r.carbs_g, r.fiber_g, r.sugars_g, r.sodium_mg, r.cup_grams,
         public.food_allergen_codes(r.id, 'contains'),
         public.food_allergen_codes(r.id, 'may_contain')
  from r
  where r.rn <= 2
  order by char_length(r.phrase) desc, r.phrase, r.rn
  limit 6;
$$;

revoke execute on function public.coach_foods_in_question(text) from public, anon;
grant execute on function public.coach_foods_in_question(text) to authenticated;

-- ---------------------------------------------------------------
-- 5) The 5 FNRI foods with the most of one nutrient per 100 g (Allen's choice B, 2026-12-21):
--    100 g fits the calories left (no limit when p_max_kcal is empty), none of the caller's listed
--    allergies ("Contains" or "May contain") and none of their foods to avoid. Ties by FNRI order.
-- ---------------------------------------------------------------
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

revoke execute on function public.coach_top_foods(text, numeric) from public, anon;
grant execute on function public.coach_top_foods(text, numeric) to authenticated;
