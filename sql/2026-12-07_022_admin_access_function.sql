-- Copy-a-link onboarding: admins manage access through the fruitstand-admin Edge Function,
-- which calls this function with the service role. The acting admin's email is recorded in the log.

alter table public.fruitstand_analysis_access_log add column if not exists actor_email text;

create or replace function public.fruitstand_log_access_change()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.fruitstand_analysis_access_log(email, old_role, new_role, old_active, new_active, actor_email)
  values (coalesce(new.email, old.email),
          case when tg_op = 'INSERT' then null else old.role end,
          case when tg_op = 'DELETE' then null else new.role end,
          case when tg_op = 'INSERT' then null else old.active end,
          case when tg_op = 'DELETE' then null else new.active end,
          nullif(current_setting('fruitstand.actor', true), ''));
  return coalesce(new, old);
end $$;

-- Upsert one person's access. NULL role/active/note = keep the current value.
create or replace function public.fruitstand_admin_set_access(
  p_actor text, p_email text, p_role text, p_active boolean, p_note text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform set_config('fruitstand.actor', lower(btrim(p_actor)), true);
  insert into public.fruitstand_analysis_access(email, role, active, note)
  values (lower(btrim(p_email)), coalesce(p_role, 'read'), coalesce(p_active, true), p_note)
  on conflict (email) do update set
    role   = coalesce(p_role,   public.fruitstand_analysis_access.role),
    active = coalesce(p_active, public.fruitstand_analysis_access.active),
    note   = coalesce(p_note,   public.fruitstand_analysis_access.note);
end $$;

revoke all on function public.fruitstand_admin_set_access(text, text, text, boolean, text)
  from public, anon, authenticated, fruitstand_mcp, fruitstand_ai_reader;
grant execute on function public.fruitstand_admin_set_access(text, text, text, boolean, text) to service_role;
