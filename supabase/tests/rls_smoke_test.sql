-- Smoke test for the chat schema: triggers, RPCs, RLS and storage policies.
--
-- Safe to run in the Supabase SQL editor at any time. Everything happens in
-- one DO block that ALWAYS ends by raising an exception, so the three
-- temporary users and all their data are rolled back. The "error" message
-- that comes back is the test report: every line should start with "ok".

do $$
declare
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  c uuid := gen_random_uuid();
  conv uuid;
  conv2 uuid;
  n int;
  r record;
  report text := '';

  -- (helpers are inlined below because DO blocks cannot declare functions)
begin
  -- ---- setup: three users; the signup trigger must create their profiles
  insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data)
  values
    (a, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
     'rls-a-' || a || '@example.test', '{"name":"Test A"}'),
    (b, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
     'rls-b-' || b || '@example.test', '{"name":"Test B"}'),
    (c, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
     'rls-c-' || c || '@example.test', '{}');

  select count(*) into n from public.profiles where id in (a, b, c);
  report := report || case when n = 3 then 'ok' else 'FAIL' end
    || ' 01 signup trigger created 3 profiles (' || n || E')\n';

  select count(*) into n from public.profiles
   where (id = a and name = 'Test A') or (id = c and name like 'rls-c-%');
  report := report || case when n = 2 then 'ok' else 'FAIL' end
    || E' 02 profile name from metadata, else from email\n';

  -- ---- as A ---------------------------------------------------------------
  perform set_config('request.jwt.claims',
    json_build_object('sub', a, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);

  conv  := public.get_or_create_direct_conversation(b);
  conv2 := public.get_or_create_direct_conversation(b);
  report := report || case when conv = conv2 then 'ok' else 'FAIL' end
    || E' 03 get_or_create reuses the existing conversation\n';

  begin
    perform public.get_or_create_direct_conversation(a);
    report := report || E'FAIL 04 chat with yourself was allowed\n';
  exception when others then
    report := report || E'ok 04 chat with yourself is rejected\n';
  end;

  -- The whole test shares one transaction timestamp, so make the conversation
  -- look a minute old; otherwise the new message would not count as unread.
  perform set_config('role', 'none', true);
  update public.conversation_participants
     set last_read_at = now() - interval '1 minute'
   where conversation_id = conv;
  perform set_config('role', 'authenticated', true);

  insert into public.messages (conversation_id, sender_id, content)
  values (conv, a, 'hello from A');
  report := report || E'ok 05 participant can send a message\n';

  begin
    insert into public.messages (conversation_id, sender_id, content)
    values (conv, b, 'forged');
    report := report || E'FAIL 06 sending as someone else was allowed\n';
  exception when others then
    report := report || E'ok 06 cannot send as someone else\n';
  end;

  begin
    insert into public.messages (conversation_id, sender_id, content)
    values (conv, a, '   ');
    report := report || E'FAIL 07 empty message was allowed\n';
  exception when others then
    report := report || E'ok 07 empty message is rejected\n';
  end;

  update public.profiles set name = 'Hacked' where id = b;
  get diagnostics n = row_count;
  report := report || case when n = 0 then 'ok' else 'FAIL' end
    || E' 08 cannot edit another profile\n';

  update public.profiles set about = 'hi' where id = a;
  get diagnostics n = row_count;
  report := report || case when n = 1 then 'ok' else 'FAIL' end
    || E' 09 can edit own profile\n';

  begin
    insert into storage.objects (bucket_id, name, owner_id)
    values ('avatars', b || '/x.png', a::text);
    report := report || E'FAIL 10 upload into another user''s avatar folder allowed\n';
  exception when others then
    report := report || E'ok 10 cannot upload into another user''s avatar folder\n';
  end;

  begin
    insert into storage.objects (bucket_id, name, owner_id)
    values ('avatars', a || '/x.png', a::text);
    report := report || E'ok 11 can upload own avatar\n';
  exception when others then
    report := report || 'FAIL 11 own avatar upload: ' || sqlerrm || E'\n';
  end;

  begin
    insert into storage.objects (bucket_id, name, owner_id)
    values ('chat-attachments', conv || '/x.png', a::text);
    report := report || E'ok 12 participant can upload an attachment\n';
  exception when others then
    report := report || 'FAIL 12 attachment upload: ' || sqlerrm || E'\n';
  end;

  -- ---- as B ---------------------------------------------------------------
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', b, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);

  select * into r from public.get_my_conversations();
  report := report
    || case when r.conversation_id = conv and r.unread_count = 1
                 and r.other_name = 'Test A'
                 and r.last_message_content = 'hello from A'
            then 'ok' else 'FAIL' end
    || E' 13 chat list row: other person, preview, unread = 1\n';

  perform public.mark_conversation_read(conv);
  select unread_count into n from public.get_my_conversations();
  report := report || case when n = 0 then 'ok' else 'FAIL' end
    || E' 14 mark_conversation_read clears the unread count\n';

  update public.conversation_participants
     set last_read_at = now() where conversation_id = conv and user_id = a;
  get diagnostics n = row_count;
  report := report || case when n = 0 then 'ok' else 'FAIL' end
    || E' 15 cannot change someone else''s read state\n';

  -- ---- as A again: the read receipt is visible ------------------------------
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', a, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);

  select count(*) into n
    from public.conversation_participants p
    join public.messages m on m.conversation_id = p.conversation_id
   where p.conversation_id = conv and p.user_id = b
     and p.last_read_at >= m.created_at;
  report := report || case when n = 1 then 'ok' else 'FAIL' end
    || E' 16 sender can see the read receipt\n';

  -- ---- as C (not a participant) --------------------------------------------
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', c, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);

  select (select count(*) from public.messages)
       + (select count(*) from public.conversations)
       + (select count(*) from public.conversation_participants)
       + (select count(*) from public.get_my_conversations())
    into n;
  report := report || case when n = 0 then 'ok' else 'FAIL' end
    || ' 17 outsider sees no conversations or messages (' || n || E')\n';

  begin
    insert into public.messages (conversation_id, sender_id, content)
    values (conv, c, 'intruder');
    report := report || E'FAIL 18 outsider could send a message\n';
  exception when others then
    report := report || E'ok 18 outsider cannot send a message\n';
  end;

  begin
    insert into storage.objects (bucket_id, name, owner_id)
    values ('chat-attachments', conv || '/y.png', c::text);
    report := report || E'FAIL 19 outsider could upload an attachment\n';
  exception when others then
    report := report || E'ok 19 outsider cannot upload an attachment\n';
  end;

  select count(*) into n from storage.objects
   where bucket_id = 'chat-attachments';
  report := report || case when n = 0 then 'ok' else 'FAIL' end
    || E' 20 outsider cannot read attachments\n';

  select count(*) into n from public.profiles where id in (a, b);
  report := report || case when n = 2 then 'ok' else 'FAIL' end
    || E' 21 signed-in users can find other profiles (search)\n';

  -- ---- as anon --------------------------------------------------------------
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  perform set_config('role', 'anon', true);
  begin
    select count(*) into n from public.profiles;
    report := report || E'FAIL 22 signed-out visitors could read profiles\n';
  exception when others then
    report := report || E'ok 22 signed-out visitors cannot read profiles\n';
  end;

  perform set_config('role', 'none', true);

  -- Always abort so nothing above is kept.
  raise exception E'RLS SMOKE TEST REPORT (all changes rolled back)\n%', report;
end;
$$;
