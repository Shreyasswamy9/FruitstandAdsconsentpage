-- NOT DEPLOYED: archived extension revision; not part of the verified production baseline.
-- Run AFTER deploying extended meta-ads-sync. Queues both independent backfills.
begin;
create or replace function public.fruitstand_geo_worker()
returns void language plpgsql security definer set search_path='' as $$
declare kind text; secret text;
begin
 perform pg_advisory_xact_lock(33400844,903);
 select decrypted_secret into strict secret from vault.decrypted_secrets where name='fruitstand_sync_trigger';
 for kind in select replace(replace(resource_name,'geo_',''),'_batch_v1','') from public.meta_sync_state
   where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb' and resource_name in ('geo_region_batch_v1','geo_comscore_market_batch_v1')
    and state->>'done'='false' and coalesce((state->>'failures')::int,0)<5
    and coalesce((state->>'lease_until')::timestamptz,'-infinity')<now()
 loop
  perform net.http_post(url:='https://jktpfzxxvaernnpxeyqt.supabase.co/functions/v1/meta-ads-sync',
   headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||secret),
   body:=jsonb_build_object('mode','geo_'||kind||'_batch'),timeout_milliseconds:=120000);
 end loop;
end $$;
revoke all on function public.fruitstand_geo_worker() from public,anon,authenticated,service_role,fruitstand_ai_reader,fruitstand_mcp;
select public.fruitstand_geo_queue('region','2026-06-01','2026-09-02');
select public.fruitstand_geo_queue('comscore_market','2026-06-01','2026-09-02');
select cron.schedule('fruitstand-geo-worker','3-59/6 * * * *','select public.fruitstand_geo_worker();');
commit;
-- Idle once done. Five consecutive errors stop requests for that type.
-- Inspect meta_geo_import_runs and meta_sync_state; do not blindly clear errors.
