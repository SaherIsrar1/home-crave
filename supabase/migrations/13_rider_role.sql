-- A new enum value must be committed before it is used, so it has its own migration.
alter type public.user_role add value if not exists 'rider';
