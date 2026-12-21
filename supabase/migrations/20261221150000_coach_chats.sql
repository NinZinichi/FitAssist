-- Step 2.9b: the coach's chat history (Allen, 2026-12-21).
-- Each user keeps their 3 most recently used chats. A 4th chat deletes the oldest one.
-- Only the owner can read or delete a chat; admins cannot (Allen's choice E).

create table public.coach_chats (
  id              bigint generated always as identity primary key,
  user_id         uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title           text not null check (char_length(btrim(title)) between 1 and 60),   -- written by the coach
  created_at      timestamptz not null default now(),
  last_message_at timestamptz not null default now(),
  unique (id, user_id)
);
create index coach_chats_user_idx on public.coach_chats (user_id, last_message_at desc, id desc);

create table public.coach_messages (
  id         bigint generated always as identity primary key,
  chat_id    bigint not null,
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  role       text not null check (role in ('user', 'coach')),
  body       text not null check (char_length(body) between 1 and 8000),
  created_at timestamptz not null default now(),
  -- both columns: a message can only be put in a chat of the same user
  foreign key (chat_id, user_id) references public.coach_chats (id, user_id) on delete cascade
);
create index coach_messages_chat_idx on public.coach_messages (chat_id, id);
create index coach_messages_user_idx on public.coach_messages (user_id);

alter table public.coach_chats enable row level security;
alter table public.coach_messages enable row level security;
create policy "coach_chats: own only" on public.coach_chats for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "coach_messages: read own" on public.coach_messages for select to authenticated
  using (user_id = (select auth.uid()));
create policy "coach_messages: add own" on public.coach_messages for insert to authenticated
  with check (user_id = (select auth.uid()));

revoke all on public.coach_chats, public.coach_messages from anon, authenticated;
grant select, insert, update, delete on public.coach_chats to authenticated;
grant select, insert on public.coach_messages to authenticated;   -- removed together with their chat

-- Only 3 chats: adding one removes everything older than the 3 most recently used.
create or replace function public.keep_three_coach_chats()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  delete from public.coach_chats c
  where c.user_id = new.user_id
    and c.id in (select x.id from public.coach_chats x
                 where x.user_id = new.user_id
                 order by x.last_message_at desc, x.id desc
                 offset 3);
  return null;
end;
$$;
revoke execute on function public.keep_three_coach_chats() from public, anon, authenticated;

create trigger coach_chats_keep_three after insert on public.coach_chats
  for each row execute function public.keep_three_coach_chats();

-- Saves one question and its answer. Continues chat p_chat_id when it is still there (it becomes
-- the newest); otherwise starts a new chat with p_title. Returns the chat's id.
-- Runs as the caller, so the rules above decide what it can touch.
create or replace function public.coach_save_exchange(
  p_chat_id bigint, p_title text, p_question text, p_reply text)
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
  insert into public.coach_messages (chat_id, role, body)
  values (v_chat, 'coach', left(p_reply, 8000));
  return v_chat;
end;
$$;
revoke execute on function public.coach_save_exchange(bigint, text, text, text) from public, anon;
grant execute on function public.coach_save_exchange(bigint, text, text, text) to authenticated;
