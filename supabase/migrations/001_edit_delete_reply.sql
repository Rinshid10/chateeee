-- Adds edit, delete and reply to an existing Leaf Chat database.
-- Only adds new columns, functions and a trigger; fails without changing
-- anything if one of them already exists.
begin;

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

commit;
