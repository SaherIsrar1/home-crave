-- The Edge Function runs as service_role. Without these grants send-push could not read or
-- update `notifications` / `device_tokens` and silently did nothing ("skipped").
grant usage on schema public to service_role;
grant select, insert, update, delete on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;
alter default privileges in schema public grant select, insert, update, delete on tables to service_role;
