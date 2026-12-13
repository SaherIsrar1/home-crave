-- The first ping() only did `select 'ok'` and the free project was still paused.
-- Now every call writes one row, so it is real database activity.
create table public.keepalive (
  id int primary key default 1 check (id = 1),
  last_ping timestamptz not null default now(),
  hits bigint not null default 0
);
alter table public.keepalive enable row level security; -- no policies: only ping() touches it
insert into public.keepalive (id) values (1);

create or replace function public.ping() returns text
language plpgsql volatile security definer set search_path = public as $f$
begin
  update public.keepalive set last_ping = now(), hits = hits + 1 where id = 1;
  return 'ok';
end;
$f$;
revoke execute on function public.ping() from public;
grant execute on function public.ping() to anon, authenticated;
