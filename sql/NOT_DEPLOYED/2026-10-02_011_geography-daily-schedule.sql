-- NOT DEPLOYED: archived extension revision; not part of the verified production baseline.
-- Install only AFTER both backfills and reconciliation pass.
-- Uses the existing function endpoint, Vault credential, state table and pg_cron.
-- Does not replace/alter ads, creatives or normal insights jobs.
begin;
create or replace function public.fruitstand_geo_daily_start()
returns text language plpgsql security definer set search_path='' as $$
declare kind text; s jsonb; end_day date:=(now() at time zone 'America/New_York')::date-1; start_day date;
begin
 perform pg_advisory_xact_lock(33400844,902);
 foreach kind in array array['region','comscore_market'] loop
  select state into s from public.meta_sync_state where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb' and resource_name='geo_'||kind||'_batch_v1';
  if s is null then raise exception 'Run and validate both initial backfills first'; end if;
  if s->>'done'='true' and (s->>'until')::date<end_day then
   start_day:=least(end_day-6,(s->>'until')::date);
   perform public.fruitstand_geo_queue(kind,start_day,end_day);
  end if;
 end loop;
 return 'Geography checked; unfinished work preserved';
end $$;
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
revoke all on function public.fruitstand_geo_daily_start(),public.fruitstand_geo_worker() from public,anon,authenticated,service_role,fruitstand_ai_reader,fruitstand_mcp;
-- Guard ensures installation alone never declares missing/failed backfills ready.
do $$ begin
 if (select count(*) from public.meta_sync_state where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb'
  and resource_name in ('geo_region_batch_v1','geo_comscore_market_batch_v1') and state->>'done'='true')<>2 then
  raise exception 'Complete and reconcile both backfills first. Transaction rolled back.';
 end if;
end $$;
select cron.schedule('fruitstand-geo-daily-start','15 9 * * *','select public.fruitstand_geo_daily_start();');
select cron.schedule('fruitstand-geo-worker','3-59/6 * * * *','select public.fruitstand_geo_worker();');
commit;
