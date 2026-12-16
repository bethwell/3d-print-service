-- Keep the admin check out of the public REST API (policies still use it).
create schema if not exists private;
grant usage on schema private to authenticated;
alter function public.is_admin() set schema private;
