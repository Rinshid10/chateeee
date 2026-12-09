-- =============================================================================
-- Chat app schema for Supabase
-- Run once in the Supabase SQL editor. It only CREATES objects: it never drops
-- or replaces anything, so it fails (and rolls back) if a name already exists.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- Tables
-- -----------------------------------------------------------------------------

create table public.profiles (
  id         uuid primary key references auth.users (id) on delete cascade,
  name       text        not null default '',
  avatar_url text,
  about      text        not null default '',
  last_seen  timestamptz not null default now(),
  created_at timestamptz not null default now(),
  constraint profiles_name_length  check (char_length(name)  <= 80),
  constraint profiles_about_length check (char_length(about) <= 280)
);

create table public.conversations (
  id              uuid primary key default gen_random_uuid(),
  created_at      timestamptz not null default now(),
  last_message_at timestamptz not null default now()
);

create table public.conversation_participants (
  conversation_id uuid        not null references public.conversations (id) on delete cascade,
  user_id         uuid        not null references public.profiles (id) on delete cascade,
  last_read_at    timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

create table public.messages (
  id              uuid primary key default gen_random_uuid(),
  conversation_id uuid        not null references public.conversations (id) on delete cascade,
  sender_id       uuid        not null references public.profiles (id) on delete cascade,
  content         text        not null default '',
  attachment_url  text,
  created_at      timestamptz not null default now(),
  constraint messages_not_empty      check (char_length(btrim(content)) > 0 or attachment_url is not null),
  constraint messages_content_length check (char_length(content) <= 4000)
);

create index messages_conversation_created_idx
  on public.messages (conversation_id, created_at desc);
create index conversation_participants_user_idx
  on public.conversation_participants (user_id);
create index conversations_last_message_idx
  on public.conversations (last_message_at desc);
create index profiles_name_idx
  on public.profiles (lower(name));

-- -----------------------------------------------------------------------------
-- Helper functions
-- -----------------------------------------------------------------------------

-- True when the calling user is a participant of the conversation.
-- SECURITY DEFINER so RLS policies can call it without recursing into the
-- conversation_participants policy.
create function public.is_participant(p_conversation_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.conversation_participants cp
    where cp.conversation_id = p_conversation_id
      and cp.user_id = (select auth.uid())
  );
$$;

-- Same check for a storage path folder, compared as text so a malformed folder
-- name simply fails the check instead of raising a cast error.
create function public.is_participant_folder(p_folder text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.conversation_participants cp
    where cp.conversation_id::text = p_folder
      and cp.user_id = (select auth.uid())
  );
$$;

-- -----------------------------------------------------------------------------
-- Triggers
-- -----------------------------------------------------------------------------

-- Create a profile row whenever a user signs up.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, name)
  values (
    new.id,
    left(coalesce(nullif(btrim(new.raw_user_meta_data ->> 'name'), ''),
                  split_part(new.email, '@', 1),
                  ''), 80)
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Stamp messages with server time so clients cannot spoof ordering.
create function public.handle_message_before_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.created_at := now();
  return new;
end;
$$;

create trigger on_message_before_insert
  before insert on public.messages
  for each row execute function public.handle_message_before_insert();

-- Keep conversations.last_message_at fresh and mark the sender as having read
-- their own message.
create function public.handle_message_after_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.conversations
     set last_message_at = new.created_at
   where id = new.conversation_id;

  update public.conversation_participants
     set last_read_at = new.created_at
   where conversation_id = new.conversation_id
     and user_id = new.sender_id;

  return new;
end;
$$;

create trigger on_message_after_insert
  after insert on public.messages
  for each row execute function public.handle_message_after_insert();

-- -----------------------------------------------------------------------------
-- RPC functions used by the app
-- -----------------------------------------------------------------------------

-- Returns the existing 1:1 conversation with another user, or creates one.
create function public.get_or_create_direct_conversation(p_other_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_conversation_id uuid;
begin
  if v_me is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  if p_other_user_id is null or p_other_user_id = v_me then
    raise exception 'Invalid user' using errcode = '22023';
  end if;
  if not exists (select 1 from public.profiles where id = p_other_user_id) then
    raise exception 'User not found' using errcode = 'P0002';
  end if;

  -- Serialise concurrent calls for the same pair of users.
  perform pg_advisory_xact_lock(
    hashtextextended(least(v_me, p_other_user_id)::text || greatest(v_me, p_other_user_id)::text, 0)
  );

  select a.conversation_id
    into v_conversation_id
    from public.conversation_participants a
    join public.conversation_participants b
      on b.conversation_id = a.conversation_id
   where a.user_id = v_me
     and b.user_id = p_other_user_id
     and (select count(*)
            from public.conversation_participants c
           where c.conversation_id = a.conversation_id) = 2
   limit 1;

  if v_conversation_id is null then
    insert into public.conversations default values
    returning id into v_conversation_id;

    insert into public.conversation_participants (conversation_id, user_id)
    values (v_conversation_id, v_me), (v_conversation_id, p_other_user_id);
  end if;

  return v_conversation_id;
end;
$$;

-- Chat list for the calling user: one row per conversation that has at least
-- one message, newest first, with the other person, a preview and unread count.
create function public.get_my_conversations()
returns table (
  conversation_id             uuid,
  last_message_at             timestamptz,
  other_user_id               uuid,
  other_name                  text,
  other_avatar_url            text,
  other_about                 text,
  other_last_seen             timestamptz,
  other_last_read_at          timestamptz,
  last_message_content        text,
  last_message_sender_id      uuid,
  last_message_attachment_url text,
  last_message_created_at     timestamptz,
  unread_count                bigint
)
language sql
stable
security invoker
set search_path = ''
as $$
  select
    c.id,
    c.last_message_at,
    p.id,
    p.name,
    p.avatar_url,
    p.about,
    p.last_seen,
    other.last_read_at,
    lm.content,
    lm.sender_id,
    lm.attachment_url,
    lm.created_at,
    (select count(*)
       from public.messages m
      where m.conversation_id = c.id
        and m.sender_id <> me.user_id
        and m.created_at > me.last_read_at)
  from public.conversation_participants me
  join public.conversations c
    on c.id = me.conversation_id
  join public.conversation_participants other
    on other.conversation_id = c.id and other.user_id <> me.user_id
  join public.profiles p
    on p.id = other.user_id
  join lateral (
    select m.content, m.sender_id, m.attachment_url, m.created_at
      from public.messages m
     where m.conversation_id = c.id
     order by m.created_at desc
     limit 1
  ) lm on true
  where me.user_id = (select auth.uid())
  order by c.last_message_at desc;
$$;

-- Marks a conversation as read for the calling user using server time.
create function public.mark_conversation_read(p_conversation_id uuid)
returns void
language sql
security invoker
set search_path = ''
as $$
  update public.conversation_participants
     set last_read_at = now()
   where conversation_id = p_conversation_id
     and user_id = (select auth.uid());
$$;

-- Updates the calling user's last_seen using server time.
create function public.touch_last_seen()
returns void
language sql
security invoker
set search_path = ''
as $$
  update public.profiles
     set last_seen = now()
   where id = (select auth.uid());
$$;

-- -----------------------------------------------------------------------------
-- Privileges
-- -----------------------------------------------------------------------------

revoke all on public.profiles, public.conversations,
              public.conversation_participants, public.messages
  from anon, authenticated;

grant select                on public.profiles                  to authenticated;
grant update (name, avatar_url, about, last_seen)
                            on public.profiles                  to authenticated;
grant select                on public.conversations             to authenticated;
grant select                on public.conversation_participants to authenticated;
grant update (last_read_at) on public.conversation_participants to authenticated;
grant select                on public.messages                  to authenticated;
grant insert (id, conversation_id, sender_id, content, attachment_url)
                            on public.messages                  to authenticated;

revoke execute on function public.is_participant(uuid)                     from public, anon;
revoke execute on function public.is_participant_folder(text)              from public, anon;
revoke execute on function public.handle_new_user()                        from public, anon, authenticated;
revoke execute on function public.handle_message_before_insert()           from public, anon, authenticated;
revoke execute on function public.handle_message_after_insert()            from public, anon, authenticated;
revoke execute on function public.get_or_create_direct_conversation(uuid)  from public, anon;
revoke execute on function public.get_my_conversations()                   from public, anon;
revoke execute on function public.mark_conversation_read(uuid)             from public, anon;
revoke execute on function public.touch_last_seen()                        from public, anon;

grant execute on function public.is_participant(uuid)                    to authenticated;
grant execute on function public.is_participant_folder(text)             to authenticated;
grant execute on function public.get_or_create_direct_conversation(uuid) to authenticated;
grant execute on function public.get_my_conversations()                  to authenticated;
grant execute on function public.mark_conversation_read(uuid)            to authenticated;
grant execute on function public.touch_last_seen()                       to authenticated;

-- -----------------------------------------------------------------------------
-- Row Level Security
-- -----------------------------------------------------------------------------

alter table public.profiles                  enable row level security;
alter table public.conversations             enable row level security;
alter table public.conversation_participants enable row level security;
alter table public.messages                  enable row level security;

-- profiles: any signed-in user can read (needed for search and chat headers);
-- a user can only edit their own row. Rows are inserted by the signup trigger.
create policy "Profiles are readable by signed-in users"
  on public.profiles for select to authenticated
  using (true);

create policy "Users can update their own profile"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- conversations: readable only by participants. They are created through
-- get_or_create_direct_conversation() and updated by the message trigger.
create policy "Participants can read their conversations"
  on public.conversations for select to authenticated
  using (public.is_participant(id));

-- conversation_participants: participants can see who is in their
-- conversations (needed for read receipts) and update only their own row.
create policy "Participants can read conversation members"
  on public.conversation_participants for select to authenticated
  using (public.is_participant(conversation_id));

create policy "Users can update their own read state"
  on public.conversation_participants for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- messages: participants can read; a participant can send as themselves.
create policy "Participants can read messages"
  on public.messages for select to authenticated
  using (public.is_participant(conversation_id));

create policy "Participants can send messages as themselves"
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.is_participant(conversation_id)
  );

-- -----------------------------------------------------------------------------
-- Realtime
-- -----------------------------------------------------------------------------

alter publication supabase_realtime add table public.messages;
alter publication supabase_realtime add table public.conversations;
alter publication supabase_realtime add table public.conversation_participants;

-- -----------------------------------------------------------------------------
-- Storage
-- -----------------------------------------------------------------------------

-- avatars: public bucket, files live at  <user id>/<file name>
-- chat-attachments: private bucket, files live at  <conversation id>/<file name>
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('avatars', 'avatars', true, 5242880,
   array['image/jpeg', 'image/png', 'image/webp', 'image/gif']),
  ('chat-attachments', 'chat-attachments', false, 20971520, null);

create policy "Avatar images are readable by anyone"
  on storage.objects for select to public
  using (bucket_id = 'avatars');

create policy "Users can upload their own avatar"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "Users can update their own avatar"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "Users can delete their own avatar"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "Participants can read chat attachments"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'chat-attachments'
    and public.is_participant_folder((storage.foldername(name))[1])
  );

create policy "Participants can upload chat attachments"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'chat-attachments'
    and public.is_participant_folder((storage.foldername(name))[1])
  );

commit;

-- -----------------------------------------------------------------------------
-- Edit, delete and reply
-- -----------------------------------------------------------------------------
-- edited_at:   set when the sender changes the text.
-- deleted_at:  set when the sender deletes the message. The row stays so the
--              other person sees "message deleted"; its text and attachment
--              are cleared.
-- reply_to_id: the message this one answers.
alter table public.messages
  add column edited_at   timestamptz,
  add column deleted_at  timestamptz,
  add column reply_to_id uuid references public.messages (id) on delete set null;

grant insert (reply_to_id) on public.messages to authenticated;

-- A reply must point at a message in the same conversation.
create function public.handle_message_reply_check()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.reply_to_id is not null and not exists (
    select 1
      from public.messages m
     where m.id = new.reply_to_id
       and m.conversation_id = new.conversation_id
  ) then
    new.reply_to_id := null;
  end if;
  return new;
end;
$$;

create trigger messages_reply_check
  before insert on public.messages
  for each row execute function public.handle_message_reply_check();

-- Only the sender can change a message, and only through these functions.
create function public.edit_message(p_message_id uuid, p_content text)
returns public.messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_message public.messages;
begin
  if char_length(btrim(coalesce(p_content, ''))) = 0 then
    raise exception 'A message cannot be empty' using errcode = '23514';
  end if;

  update public.messages
     set content = btrim(p_content),
         edited_at = now()
   where id = p_message_id
     and sender_id = (select auth.uid())
     and deleted_at is null
  returning * into v_message;

  if not found then
    raise exception 'Message not found' using errcode = '42501';
  end if;
  return v_message;
end;
$$;

create function public.delete_message(p_message_id uuid)
returns public.messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_message public.messages;
begin
  update public.messages
     set content = 'Message deleted',
         attachment_url = null,
         edited_at = null,
         deleted_at = now()
   where id = p_message_id
     and sender_id = (select auth.uid())
     and deleted_at is null
  returning * into v_message;

  if not found then
    raise exception 'Message not found' using errcode = '42501';
  end if;
  return v_message;
end;
$$;

revoke execute on function public.handle_message_reply_check() from public, anon, authenticated;
revoke execute on function public.edit_message(uuid, text)     from public, anon;
revoke execute on function public.delete_message(uuid)         from public, anon;
grant  execute on function public.edit_message(uuid, text)     to authenticated;
grant  execute on function public.delete_message(uuid)         to authenticated;
