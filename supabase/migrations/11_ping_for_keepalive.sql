-- A harmless public function the GitHub keep-awake job calls so the free project never pauses.
create or replace function public.ping() returns text
language sql stable set search_path = public as $f$ select 'ok'::text; $f$;
revoke execute on function public.ping() from public;
grant execute on function public.ping() to anon, authenticated;
