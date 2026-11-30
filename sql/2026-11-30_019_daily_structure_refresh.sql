-- APPLIED 2026-11-30 (job fruitstand-structure-refresh active).
-- Daily refresh of campaign / ad set setup and recent creatives (meta-ads-sync v15, mode structure_refresh).
-- GET-only toward Meta. Same trigger mechanism as fruitstand_continue_daily_refresh (Vault secret, pg_net).
-- Callable only by postgres; never by the MCP reader roles.

create or replace function public.fruitstand_structure_refresh()
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  secret text;
  request_id bigint;
begin
  select decrypted_secret into strict secret from vault.decrypted_secrets
    where name = 'fruitstand_sync_trigger';
  select net.http_post(
    url := 'https://jktpfzxxvaernnpxeyqt.supabase.co/functions/v1/meta-ads-sync',
    headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||secret),
    body := jsonb_build_object('mode','structure_refresh'),
    timeout_milliseconds := 140000) into request_id;
  return request_id;
end $$;
revoke all on function public.fruitstand_structure_refresh()
  from public, anon, authenticated, service_role, fruitstand_mcp, fruitstand_ai_reader;

-- 09:20 UTC daily (after fruitstand-daily-start at 09:00).
select cron.schedule('fruitstand-structure-refresh', '20 9 * * *',
  'select public.fruitstand_structure_refresh();');
