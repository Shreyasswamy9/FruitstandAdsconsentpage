-- Run once in Supabase SQL Editor as postgres.
-- Uses the deployed meta-ads-sync unchanged. No Meta write requests.
-- Keeps history and raw evidence; does not delete any reporting data.
begin;

do $$
begin
  if not exists (select 1 from vault.decrypted_secrets where name = 'fruitstand_sync_trigger') then
    raise exception 'Missing Vault secret fruitstand_sync_trigger; no changes applied';
  end if;
  if (select count(*) from public.meta_sync_state
      where connection_id = '1458822c-cbfe-42c0-b00c-6a80c058e7eb'
      and resource_name in ('ads_batch_v1','insights_batch_v1','creative_batch_v1')
      and state->>'done' = 'true') <> 3 then
    raise exception 'Existing imports must all be complete before installing this schedule';
  end if;
end $$;

-- Definer functions are callable only by postgres; never by the MCP reader.
create or replace function public.fruitstand_start_daily_refresh()
returns text language plpgsql security definer set search_path = '' as $$
declare
  cid constant uuid := '1458822c-cbfe-42c0-b00c-6a80c058e7eb';
  today_local date := (now() at time zone 'America/New_York')::date;
  end_day date := today_local - 1;
  start_day date := today_local - 7;
  previous_end date;
  saved jsonb;
  kind text;
  rid uuid;
  version text;
begin
  perform pg_advisory_xact_lock(33400844, 901);
  if exists (select 1 from public.meta_sync_state where connection_id=cid
    and resource_name in ('ads_batch_v1','insights_batch_v1')
    and coalesce(state->>'done','false') <> 'true') then
    return 'Unfinished work preserved; worker will resume it';
  end if;
  select state into strict saved from public.meta_sync_state
    where connection_id=cid and resource_name='insights_batch_v1';
  previous_end := (saved->>'until')::date;
  if saved->>'daily_refresh' = 'true' and previous_end >= end_day then
    return 'Already refreshed through yesterday';
  end if;
  -- Include the previous endpoint to refresh any previously partial day.
  start_day := least(start_day, coalesce(previous_end,start_day));
  select api_version into version from public.meta_sync_runs
    where id=(saved->>'run_id')::uuid;
  if version is null then raise exception 'Cannot determine previous API version'; end if;
  foreach kind in array array['ads','insights'] loop
    insert into public.meta_sync_runs(connection_id,sync_type,status,
      requested_since,requested_until,api_version,metadata)
    values(cid,case when kind='ads' then 'objects' else 'insights' end,'running',
      case when kind='insights' then start_day end,
      case when kind='insights' then end_day end,version,
      jsonb_build_object('mode',kind||'_batch','timezone','America/New_York',
        'action_report_time','impression','use_unified_attribution_setting',true,
        'daily_refresh',true)) returning id into rid;
    update public.meta_sync_state set state=jsonb_build_object(
      'run_id',rid,'pages',0,'rows',0,'after',null,'done',false,
      'since',start_day,'until',end_day,'day',start_day,'daily_refresh',true)
    where connection_id=cid and resource_name=kind||'_batch_v1';
  end loop;
  return 'Queued ads and insights through '||end_day;
end $$;
revoke all on function public.fruitstand_start_daily_refresh() from public,anon,authenticated,service_role,fruitstand_mcp,fruitstand_ai_reader;

create or replace function public.fruitstand_continue_daily_refresh()
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  cid constant uuid := '1458822c-cbfe-42c0-b00c-6a80c058e7eb';
  resource text;
  secret text;
  request_id bigint;
  last_dispatch timestamptz;
begin
  perform pg_advisory_xact_lock(33400844, 901);
  select watermark into last_dispatch from public.meta_sync_state
    where connection_id=cid and resource_name='daily_dispatch_v1';
  -- Space HTTP requests, including accidental repeated manual calls.
  if last_dispatch > now()-interval '5 minutes' then return null; end if;
  select resource_name into resource from public.meta_sync_state
    where connection_id=cid and resource_name in ('ads_batch_v1','insights_batch_v1')
      and state->>'done'='false'
    order by case when resource_name='ads_batch_v1' then 0 else 1 end limit 1;
  if resource is null then return null; end if;
  select decrypted_secret into strict secret from vault.decrypted_secrets
    where name='fruitstand_sync_trigger';
  select net.http_post(
    url:='https://jktpfzxxvaernnpxeyqt.supabase.co/functions/v1/meta-ads-sync',
    headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||secret),
    body:=jsonb_build_object('mode',replace(resource,'_v1','')),
    timeout_milliseconds:=120000) into request_id;
  insert into public.meta_sync_state(connection_id,resource_name,watermark,state)
    values(cid,'daily_dispatch_v1',now(),jsonb_build_object('request_id',request_id))
    on conflict(connection_id,resource_name) do update
      set watermark=excluded.watermark,state=excluded.state;
  return request_id;
end $$;
revoke all on function public.fruitstand_continue_daily_refresh() from public,anon,authenticated,service_role,fruitstand_mcp,fruitstand_ai_reader;

-- Disable the old workers; preserve their definitions for rollback.
select cron.alter_job(job_id:=jobid,active:=false)
from cron.job where jobname in
 ('fruitstand-creatives-batch','fruitstand-ads-batch','fruitstand-insights-batch');

-- pg_cron uses UTC here: 09:00 = 05:00 EDT / 04:00 EST.
select cron.schedule('fruitstand-daily-start','0 9 * * *',
  'select public.fruitstand_start_daily_refresh();');
-- One small page every six minutes only while a batch is unfinished.
select cron.schedule('fruitstand-daily-worker','*/6 * * * *',
  'select public.fruitstand_continue_daily_refresh();');
commit;

select jobid,jobname,schedule,active from cron.job order by jobid;
-- To start the first refresh now, run separately after installation:
-- select public.fruitstand_start_daily_refresh();
-- The worker picks it up automatically within six minutes.
