-- APPLIED 2026-12-07. Verified: shreyas = admin; log not readable by anon/authenticated; reader cannot update.
-- Roles for Fruitstand Analysis access.
--   read  = ask questions and get reports only (the team default)
--   write = read + may request/approve budget changes (only via a future, separate write connector)
--   admin = write + may grant access and change roles (Shreyas, Ted)
-- The read-only reporting connector has no write tools for any role.
-- Every insert/update/delete on the access list is logged in fruitstand_analysis_access_log.

alter table public.fruitstand_analysis_access
  add column if not exists role text not null default 'read'
  check (role in ('read', 'write', 'admin'));

comment on column public.fruitstand_analysis_access.role is
  'read = ask questions only; write = may request/approve budget changes (future write connector); admin = write + may grant access. Only admins change roles.';

update public.fruitstand_analysis_access set role = 'admin' where email = 'shreyas@fruitstandny.com';

create table if not exists public.fruitstand_analysis_access_log (
  id          bigint generated always as identity primary key,
  email       text not null,
  old_role    text,
  new_role    text,
  old_active  boolean,
  new_active  boolean,
  changed_at  timestamptz not null default now(),
  changed_by  text not null default current_user
);
alter table public.fruitstand_analysis_access_log enable row level security;
grant select on public.fruitstand_analysis_access_log to fruitstand_ai_reader;
create policy fruitstand_ai_read on public.fruitstand_analysis_access_log
  for select to fruitstand_ai_reader using (true);

create or replace function public.fruitstand_log_access_change()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.fruitstand_analysis_access_log(email, old_role, new_role, old_active, new_active)
  values (coalesce(new.email, old.email),
          case when tg_op = 'INSERT' then null else old.role end,
          case when tg_op = 'DELETE' then null else new.role end,
          case when tg_op = 'INSERT' then null else old.active end,
          case when tg_op = 'DELETE' then null else new.active end);
  return coalesce(new, old);
end $$;
revoke all on function public.fruitstand_log_access_change() from public, anon, authenticated, fruitstand_mcp, fruitstand_ai_reader;

create trigger fruitstand_access_audit
  after insert or update or delete on public.fruitstand_analysis_access
  for each row execute function public.fruitstand_log_access_change();

-- Record the initial admin promotion (made before the trigger existed).
insert into public.fruitstand_analysis_access_log(email, old_role, new_role, old_active, new_active)
values ('shreyas@fruitstandny.com', 'read', 'admin', true, true);
