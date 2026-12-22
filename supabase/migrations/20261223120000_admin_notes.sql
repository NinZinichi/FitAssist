-- Step 3.6: Web Admin, RAG Documents page (the AI coach's notes; Allen's choices, 2026-12-22).
-- 1) rag_documents: who added a note (like foods.added_by) and which 22 came with the app. The name tag never
--    changes. Users can read only the notes that are switched on.
-- 2) The page's functions. They run with the caller's own rights and refuse anyone who is not an admin.
--    "Try a question" uses the coach's own search_rag_documents(), so it needs nothing new.
-- 3) Four notes lose the facts an admin can change on the other pages (routine names, how many meals ...).

-- ---------------------------------------------------------------
-- 1) The notes
-- ---------------------------------------------------------------
-- added_by is empty for the starting notes, and when that admin's account was deleted.
alter table public.rag_documents
  add column added_by uuid references auth.users (id) on delete set null,
  add column starting_note boolean not null default false;
create index rag_documents_added_by_idx on public.rag_documents (added_by) where added_by is not null;

create function public.note_keep_facts()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Written by the database, never by the page (same as dishes, 3.4).
  if current_user = 'authenticated' then
    if tg_op = 'UPDATE' then
      new.name := old.name;
      new.added_by := old.added_by;
      new.starting_note := old.starting_note;
    else
      new.added_by := auth.uid();
      new.starting_note := false;
    end if;
  end if;
  return new;
end;
$$;
revoke execute on function public.note_keep_facts() from public, anon, authenticated;
create trigger rag_documents_keep_facts before insert or update on public.rag_documents
  for each row execute function public.note_keep_facts();

-- A note that is switched off is for admins only (the "admin write" rule lets them read every note).
drop policy "rag_documents: read" on public.rag_documents;
create policy "rag_documents: read" on public.rag_documents for select to authenticated using (active);

-- ---------------------------------------------------------------
-- 2) The page
-- ---------------------------------------------------------------
-- The list: every word must be in the title, name tag, source or note; matches in the title first.
create function public.admin_list_notes(
  p_search text default null,
  p_active boolean default null,
  p_id     bigint default null, -- one note (its page)
  p_limit  int default 10,
  p_offset int default 0
)
returns table (
  id bigint, name text, title text, body text, source text, active boolean,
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
  select d.id, d.name, d.title, d.body, d.source, d.active,
         case when d.starting_note then 'admin'
              when p.id is not null then coalesce(nullif(concat_ws(' ', p.first_name, p.last_name), ''), 'admin') end,
         d.updated_at, count(*) over ()
  from public.rag_documents d
  left join public.profiles p on p.id = d.added_by
  where (p_id is null or d.id = p_id)
    and (p_active is null or d.active = p_active)
    and not exists (
      select 1 from regexp_split_to_table(q, ' ') w
      where w <> '' and strpos(lower(concat_ws(' ', d.title, d.name, d.source, d.body)), w) = 0)
  order by (strpos(lower(d.title), q) = 0), lower(d.title), d.id
  limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0);
end;
$$;

-- Saves a note. p_id empty = a new one: its name tag is made from the title ("Drinking water" ->
-- drinking-water, or drinking-water-2 when that is taken) and stays the same when the title changes later.
-- p_updated_at = the note as the admin opened it: when someone else saved it meanwhile, nothing is overwritten.
create function public.admin_save_note(
  p_id         bigint,
  p_updated_at timestamptz,
  p_title      text,
  p_body       text,
  p_source     text,
  p_active     boolean
)
returns bigint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_title  text := regexp_replace(trim(coalesce(p_title, '')), '\s+', ' ', 'g');
  v_body   text := btrim(coalesce(p_body, ''), E' \n\r\t');
  v_source text := regexp_replace(trim(coalesce(p_source, '')), '\s+', ' ', 'g');
  base     text;
  tag      text;
  n        int := 1;
  now_at   timestamptz;
  v_id     bigint := p_id;
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;

  if p_id is null then
    base := translate(lower(v_title), 'ñáàâäéèêëíìîïóòôöúùûü', 'naaaaeeeeiiiioooouuuu');
    base := trim(both '-' from left(trim(both '-' from regexp_replace(base, '[^a-z0-9]+', '-', 'g')), 55));
    if base = '' then
      raise exception 'The title needs a letter or a number' using errcode = 'P0001', hint = 'title';
    end if;
    perform pg_advisory_xact_lock(360036);   -- one new note at a time, so two never get the same tag
    tag := base;
    while exists (select 1 from public.rag_documents d where d.name = tag) loop
      n := n + 1;
      tag := base || '-' || n;
    end loop;
    insert into public.rag_documents (name, title, body, source, active)
    values (tag, v_title, v_body, v_source, coalesce(p_active, true))
    returning id into v_id;
  else
    select d.updated_at into now_at from public.rag_documents d where d.id = p_id for update;
    if not found then
      raise exception 'This note no longer exists' using errcode = 'P0002', hint = 'gone';
    end if;
    if p_updated_at is distinct from now_at then
      raise exception 'Someone else changed this note' using errcode = 'P0001', hint = 'changed';
    end if;
    update public.rag_documents d
    set title = v_title, body = v_body, source = v_source, active = coalesce(p_active, d.active)
    where d.id = p_id;
  end if;
  return v_id;
end;
$$;

create function public.admin_delete_note(p_id bigint)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only an admin can do this' using errcode = '42501', hint = 'not_admin';
  end if;
  delete from public.rag_documents d where d.id = p_id;
  if not found then
    raise exception 'This note no longer exists' using errcode = 'P0002', hint = 'gone';
  end if;
end;
$$;

revoke execute on function public.admin_list_notes(text, boolean, bigint, int, int) from public, anon;
revoke execute on function public.admin_save_note(bigint, timestamptz, text, text, text, boolean) from public, anon;
revoke execute on function public.admin_delete_note(bigint) from public, anon;
grant execute on function public.admin_list_notes(text, boolean, bigint, int, int) to authenticated;
grant execute on function public.admin_save_note(bigint, timestamptz, text, text, text, boolean) to authenticated;
grant execute on function public.admin_delete_note(bigint) to authenticated;

-- ---------------------------------------------------------------
-- 3) The 22 starting notes
-- ---------------------------------------------------------------
update public.rag_documents set starting_note = true;

update public.rag_documents set body = replace(body,
  'The routines are made by the team''s coach. Beginner has 1 routine (full body), Intermediate 2 (Legs, Shoulders, Biceps and Abs; Chest, Back, Triceps and Abs), Advanced 3 (Legs, Shoulders and Abs; Chest, Back, Biceps and Abs; Back, Triceps and Abs). Each comes in a bodyweight and a dumbbell version.',
  'Each fitness level (Beginner, Intermediate, Advanced) has its own routines, made by the FitAssist team, in a bodyweight and a dumbbell version.')
where name = 'levels-and-routines';

update public.rag_documents set body = replace(body,
  ' For now there are 8 meals, each 1 serving = 100 g until the dietitian gives real serving sizes.', '')
where name = 'recommended-meals';

update public.rag_documents set body = replace(replace(body,
  'holds (like Plank or Superman Hold) count down', 'holds count down'),
  'a rest timer, usually 30 seconds; each', 'a rest timer; each')
where name = 'workout-screen';

update public.rag_documents set body = replace(body,
  ' (for example Goblet Squat, Single-Arm Row, Concentration Curl)', '')
where name = 'dumbbells';
