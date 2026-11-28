create extension if not exists pg_net with schema extensions;

-- Every new notification is handed to the send-push Edge Function (it sends each one only once).
create function public.push_new_notification() returns trigger
language plpgsql security definer set search_path = public, extensions as $f$
begin
  perform net.http_post(
    url := 'https://dmgscczhdzinsonahqpy.supabase.co/functions/v1/send-push',
    headers := '{"Content-Type":"application/json"}'::jsonb,
    body := jsonb_build_object('id', new.id));
  return new;
exception when others then
  return new; -- a failed push must never block an order or a message
end;
$f$;
revoke execute on function public.push_new_notification() from public, anon, authenticated;
create trigger notifications_push after insert on public.notifications
  for each row execute function public.push_new_notification();
