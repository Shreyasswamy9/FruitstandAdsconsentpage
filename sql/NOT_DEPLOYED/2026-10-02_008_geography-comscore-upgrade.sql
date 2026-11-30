-- NOT DEPLOYED: archived extension revision; not part of the verified production baseline.
-- Additive migration. Run as postgres in Supabase SQL Editor BEFORE deploying.
-- Existing user-created geography tables are required; transaction fails if incompatible.
begin;
do $$ begin
 if to_regclass('public.meta_geo_insights') is null or to_regclass('public.meta_geo_import_runs') is null then
  raise exception 'Existing meta_geo_insights and meta_geo_import_runs are required';
 end if;
end $$;
-- Fail before changing schema when known source-table assumptions are not met.
do $$
declare c text;
begin
 foreach c in array array['account_id','campaign_id','geo_type','geo_key','geo_name','currency','attribution_setting','action_report_time'] loop
  if not exists(select 1 from information_schema.columns where table_schema='public' and table_name='meta_geo_insights' and column_name=c and data_type in ('text','character varying')) then
   raise exception 'meta_geo_insights.% must be text/varchar; inspect actual schema before adapting',c;
  end if;
 end loop;
 foreach c in array array['reach','actions','action_values','purchase_roas'] loop
  if not exists(select 1 from information_schema.columns where table_schema='public' and table_name='meta_geo_insights' and column_name=c and is_nullable='YES') then
   raise exception 'meta_geo_insights.% must permit NULL to avoid inventing aggregate values',c;
  end if;
 end loop;
 if not exists(select 1 from information_schema.columns where table_schema='public' and table_name='meta_geo_insights' and column_name='raw_response' and data_type='jsonb') then
  raise exception 'meta_geo_insights.raw_response must be JSONB';
 end if;
end $$;
-- Keep historical DMA records; new market data has its own explicit type.
alter table public.meta_geo_insights drop constraint if exists meta_geo_insights_geo_type_check;
alter table public.meta_geo_insights add constraint meta_geo_insights_geo_type_check
 check (geo_type in ('country','region','dma','comscore_market'));
alter table public.meta_geo_import_runs add column if not exists geo_job_id uuid;
create unique index if not exists meta_geo_job_id_unique on public.meta_geo_import_runs(geo_job_id);
-- Short-lived per-day staging, necessary for pagination and mixed attribution.
create table if not exists public.meta_geo_page_stage (
 job_id uuid not null, page integer not null, rows jsonb not null,
 primary key(job_id,page)
);
alter table public.meta_geo_page_stage enable row level security;
revoke all on public.meta_geo_page_stage from public,anon,authenticated,fruitstand_ai_reader,fruitstand_mcp;
alter table public.meta_geo_insights enable row level security;
alter table public.meta_geo_import_runs enable row level security;
revoke all on public.meta_geo_insights,public.meta_geo_import_runs from public,anon,authenticated;
grant select on public.meta_geo_insights,public.meta_geo_import_runs to fruitstand_ai_reader;
drop policy if exists fruitstand_geo_reader on public.meta_geo_insights;
create policy fruitstand_geo_reader on public.meta_geo_insights for select to fruitstand_ai_reader using (account_id::text='33400844');
drop policy if exists fruitstand_geo_runs_reader on public.meta_geo_import_runs;
create policy fruitstand_geo_runs_reader on public.meta_geo_import_runs for select to fruitstand_ai_reader using (connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb');

create or replace function public.fruitstand_geo_queue(p_kind text,p_since date,p_until date)
returns text language plpgsql security definer set search_path='' as $$
declare s jsonb; job uuid:=gen_random_uuid(); cid uuid:='1458822c-cbfe-42c0-b00c-6a80c058e7eb';
begin
 if p_kind not in ('region','comscore_market') or p_since is null or p_until is null or p_since>p_until or p_until-p_since>365 then raise exception 'Invalid geo range/type'; end if;
 perform pg_advisory_xact_lock(33400844,902);
 select state into s from public.meta_sync_state where connection_id=cid and resource_name='geo_'||p_kind||'_batch_v1';
 if s is not null and coalesce(s->>'done','false')<>'true' then return 'Existing job preserved; resume or investigate it'; end if;
 insert into public.meta_geo_import_runs(geo_job_id,connection_id,geo_type,requested_since,requested_until,status,pages_received,rows_upserted,started_at)
 values(job,cid,p_kind,p_since,p_until,'running',0,0,now());
 insert into public.meta_sync_state(connection_id,resource_name,state)
 values(cid,'geo_'||p_kind||'_batch_v1',jsonb_build_object('job_id',job,'since',p_since,'until',p_until,'day',p_since,'pages',0,'rows',0,'after',null,'done',false,'failures',0,'scope','all_returned_geographies'))
 on conflict(connection_id,resource_name) do update set state=excluded.state;
 return 'Queued '||p_kind||' '||p_since||' through '||p_until;
end $$;

create or replace function public.fruitstand_geo_claim(p_kind text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare s jsonb; token uuid:=gen_random_uuid(); cid uuid:='1458822c-cbfe-42c0-b00c-6a80c058e7eb';
begin
 if p_kind not in ('region','comscore_market') then raise exception 'Invalid geography'; end if;
 perform pg_advisory_xact_lock(33400844,902);
 select state into s from public.meta_sync_state where connection_id=cid and resource_name='geo_'||p_kind||'_batch_v1' for update;
 if s is null or s->>'done'='true' or (s->>'failures')::int>=5 or (s->>'lease_until')::timestamptz>now() then return null; end if;
 update public.meta_sync_state set state=s||jsonb_build_object('lease',token,'lease_until',now()+interval '3 minutes') where connection_id=cid and resource_name='geo_'||p_kind||'_batch_v1';
 return jsonb_build_object('state',s,'lease',token);
end $$;

create or replace function public.fruitstand_geo_commit(p_kind text,p_lease uuid,p_rows jsonb,p_after text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare s jsonb; job uuid; day date; n integer:=0; pages integer; finished boolean;
 cid uuid:='1458822c-cbfe-42c0-b00c-6a80c058e7eb';
begin
 perform pg_advisory_xact_lock(33400844,902);
 select state into strict s from public.meta_sync_state where connection_id=cid and resource_name='geo_'||p_kind||'_batch_v1' for update;
 if s->>'lease' is distinct from p_lease::text or s->>'done'='true' then raise exception 'Stale geo lease'; end if;
 if jsonb_typeof(p_rows)<>'array' then raise exception 'Expected row array'; end if;
 job:=(s->>'job_id')::uuid; day:=(s->>'day')::date; pages:=(s->>'pages')::int+1;
 insert into public.meta_geo_page_stage values(job,pages,p_rows);
 if p_after is null then
  -- One complete day replaces its previous snapshot atomically, including removed rows.
  -- Never expose a partial page set to reporting.
  if exists(select 1 from public.meta_geo_page_stage t cross join lateral jsonb_array_elements(t.rows) r
    where t.job_id=job and (r->>'date_start' is distinct from day::text or r->>'date_stop' is distinct from day::text
      or r->>'account_id' is distinct from '33400844' or nullif(r->>'attribution_setting','') is null
      or nullif(r->>'account_currency','') is null or r->>p_kind is null)) then raise exception 'Invalid staged row'; end if;
  -- Duplicate ad/geography identities across pages indicate unstable pagination.
  if exists(select 1 from public.meta_geo_page_stage t cross join lateral jsonb_array_elements(t.rows) r where t.job_id=job
    group by r->>'ad_id',r->>p_kind,r->>'account_currency',r->>'attribution_setting' having count(*)>1) then raise exception 'Duplicate Meta page identities'; end if;
  delete from public.meta_geo_insights where connection_id=cid and account_id::text='33400844' and geo_type=p_kind and date_start=day and date_stop=day and action_report_time='impression';
  insert into public.meta_geo_insights(connection_id,account_id,date_start,date_stop,geo_type,geo_key,geo_name,campaign_id,campaign_name,
   spend,impressions,reach,clicks,link_clicks,reported_purchases,attributed_purchase_value,currency,attribution_setting,action_report_time,
   actions,action_values,purchase_roas,raw_response,imported_at)
  select cid,'33400844',day,day,p_kind,r->>p_kind,r->>p_kind,r->>'campaign_id',max(r->>'campaign_name'),
   sum((r->>'spend')::numeric),sum((r->>'impressions')::bigint),null,sum((r->>'clicks')::bigint),sum((r->>'inline_link_clicks')::bigint),
   sum((r->>'reported_purchases')::numeric),sum((r->>'attributed_purchase_value')::numeric),r->>'account_currency',r->>'attribution_setting','impression',
   null,null,null,jsonb_build_object('source_level','ad','scope','all_returned_geographies','source_breakdown',p_kind,
    'reach_note','Ad reach is non-additive; available per ad in source_rows',
    'missing_purchase_rows',count(*) filter(where r->>'reported_purchases' is null),
    'missing_purchase_value_rows',count(*) filter(where r->>'attributed_purchase_value' is null),
    'source_rows',jsonb_agg(r)),now()
  from public.meta_geo_page_stage t cross join lateral jsonb_array_elements(t.rows) r where t.job_id=job
  group by r->>p_kind,r->>'campaign_id',r->>'account_currency',r->>'attribution_setting';
  get diagnostics n=row_count;
  delete from public.meta_geo_page_stage where job_id=job;
 end if;
 finished:=p_after is null and day=(s->>'until')::date;
 s:=s||jsonb_build_object('pages',pages,'rows',(s->>'rows')::int+n,'after',p_after,'day',case when p_after is null and not finished then day+1 else day end,
   'done',finished,'lease',null,'lease_until',null,'failures',0,'error',null);
 update public.meta_sync_state set state=s where connection_id=cid and resource_name='geo_'||p_kind||'_batch_v1';
 update public.meta_geo_import_runs set pages_received=pages,rows_upserted=(s->>'rows')::int,status=case when finished then 'succeeded' else 'running' end,
  completed_at=case when finished then now() else null end,error_message=null where geo_job_id=job;
 return jsonb_build_object('ok',true,'geo_type',p_kind,'state',s);
end $$;

create or replace function public.fruitstand_geo_error(p_kind text,p_lease uuid,p_error text)
returns void language plpgsql security definer set search_path='' as $$
declare s jsonb;
begin
 perform pg_advisory_xact_lock(33400844,902);
 select state into strict s from public.meta_sync_state where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb' and resource_name='geo_'||p_kind||'_batch_v1' for update;
 if s->>'lease' is distinct from p_lease::text then return; end if;
 s:=s||jsonb_build_object('lease',null,'lease_until',null,'error',left(p_error,1000),'failures',coalesce((s->>'failures')::int,0)+1);
 update public.meta_sync_state set state=s where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb' and resource_name='geo_'||p_kind||'_batch_v1';
 update public.meta_geo_import_runs set error_message=left(p_error,1000),status=case when (s->>'failures')::int>=5 then 'failed' else 'running' end where geo_job_id=(s->>'job_id')::uuid;
end $$;

revoke all on function public.fruitstand_geo_queue(text,date,date),public.fruitstand_geo_claim(text),public.fruitstand_geo_commit(text,uuid,jsonb,text),public.fruitstand_geo_error(text,uuid,text) from public,anon,authenticated,fruitstand_ai_reader,fruitstand_mcp;
grant execute on function public.fruitstand_geo_claim(text),public.fruitstand_geo_commit(text,uuid,jsonb,text),public.fruitstand_geo_error(text,uuid,text) to service_role;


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
-- Preserve historical DMA failure, stop stale retry eligibility, leave Region alone.
update public.meta_sync_state set state=state||jsonb_build_object('failures',5)
where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb' and resource_name='geo_dma_batch_v1' and state->>'done'='false';
update public.meta_geo_import_runs set status='failed' where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb' and geo_type='dma' and status='running';
commit;
-- Deploy the new importer BEFORE queueing the new type.
