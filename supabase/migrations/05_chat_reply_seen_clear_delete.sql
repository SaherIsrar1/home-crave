-- Chat: reply-to, delete your own message, seen ticks (read_at already exists), clear chat for yourself.
alter table public.messages
  add column reply_to uuid references public.messages(id) on delete set null,
  add column reply_preview text,
  add column reply_sender uuid references public.profiles(id);

-- A policy cannot read its own table (infinite recursion), so the check lives in a definer helper.
create function public.reply_target_ok(p_reply uuid, p_conversation uuid) returns boolean
language sql stable security definer set search_path = public as $f$
  select p_reply is null or exists (select 1 from public.messages m where m.id = p_reply and m.conversation_id = p_conversation);
$f$;
revoke execute on function public.reply_target_ok(uuid, uuid) from public, anon;
grant execute on function public.reply_target_ok(uuid, uuid) to authenticated;

drop policy "messages: participants send" on public.messages;
create policy "messages: participants send" on public.messages for insert to authenticated with check (
  sender_id = (select auth.uid()) and (select public.is_conv_party(conversation_id)) and (select public.reply_target_ok(reply_to, conversation_id)));
create policy "messages: delete your own" on public.messages for delete to authenticated using (sender_id = (select auth.uid()));
grant delete on public.messages to authenticated;
alter table public.messages replica identity full;   -- so realtime delete events carry the row

-- "Clear chat" hides the old messages for ONE person only (the other person keeps them).
create table public.chat_clears (
  user_id uuid not null references public.profiles(id) on delete cascade,
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  cleared_at timestamptz not null default now(),
  primary key (user_id, conversation_id)
);
alter table public.chat_clears enable row level security;
create policy "chat_clears: see own" on public.chat_clears for select to authenticated using (user_id = (select auth.uid()));
revoke all on public.chat_clears from authenticated;
grant select on public.chat_clears to authenticated;

create function public.clear_chat(p_conversation uuid) returns void
language plpgsql security definer set search_path = public as $f$
begin
  if not public.is_conv_party(p_conversation) then raise exception 'Not allowed' using errcode = '42501'; end if;
  insert into public.chat_clears (user_id, conversation_id, cleared_at) values (auth.uid(), p_conversation, now())
  on conflict (user_id, conversation_id) do update set cleared_at = now();
end;
$f$;
revoke execute on function public.clear_chat(uuid) from public, anon;
grant execute on function public.clear_chat(uuid) to authenticated;
