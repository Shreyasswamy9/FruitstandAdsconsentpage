-- NOT DEPLOYED: archived extension revision; not part of the verified production baseline.
-- Additive: no changes to campaign/ad/creative/geography/normal insights tables.
begin;
create table public.meta_demographic_import_runs(
 id uuid primary key default gen_random_uuid(),connection_id uuid not null references public.meta_connections(id),
 breakdown_type text not null check(breakdown_type in ('age','gender','age_gender')),
 requested_since date not null,requested_until date not null,check(requested_until>=requested_since),
 status text not null default 'running' check(status in ('running','imported','failed')),
 validation_status text not null default 'pending' check(validation_status in ('pending','passed','failed')),
 pages_received integer not null default 0,rows_upserted bigint not null default 0,days_processed integer not null default 0,
 retry_count integer not null default 0,error_message text,started_at timestamptz not null default now(),completed_at timestamptz,
 validated_at timestamptz,validation_details jsonb,metadata jsonb not null default '{"account_id":"33400844","timezone":"America/New_York","action_report_time":"impression","use_unified_attribution_setting":true}'
);
create table public.meta_demographic_insights(
 id bigint generated always as identity primary key,connection_id uuid not null references public.meta_connections(id),
 account_id text not null,date_start date not null,date_stop date not null check(date_start=date_stop),
 breakdown_type text not null check(breakdown_type in ('age','gender','age_gender')),age text,gender text,
 campaign_id text not null,campaign_name text,ad_set_id text,ad_set_name text,ad_id text not null,ad_name text,
 spend numeric,impressions bigint,reach bigint,clicks bigint,link_clicks bigint,ctr numeric,cpc numeric,cpm numeric,
 reported_purchases numeric,attributed_purchase_value numeric,cost_per_purchase numeric,roas numeric,
 currency text not null,attribution_setting text not null,action_report_time text not null check(action_report_time='impression'),
 raw_response jsonb not null,source_run_id uuid not null references public.meta_demographic_import_runs(id),imported_at timestamptz not null default now(),
 check ((breakdown_type='age' and age is not null and gender is null) or
        (breakdown_type='gender' and gender is not null and age is null) or
        (breakdown_type='age_gender' and age is not null and gender is not null))
);
create unique index meta_demographic_identity on public.meta_demographic_insights
(connection_id,account_id,date_start,date_stop,breakdown_type,coalesce(age,''),coalesce(gender,''),campaign_id,coalesce(ad_set_id,''),ad_id,currency,attribution_setting,action_report_time);
create index meta_demographic_dates on public.meta_demographic_insights(account_id,breakdown_type,date_start);
create table public.meta_demographic_days(
 run_id uuid references public.meta_demographic_import_runs(id) on delete cascade,report_date date not null,
 rows_saved integer not null,completed_at timestamptz not null default now(),primary key(run_id,report_date)
);
create table public.meta_demographic_page_stage(job_id uuid references public.meta_demographic_import_runs(id) on delete cascade,page integer,rows jsonb not null,primary key(job_id,page));
alter table public.meta_demographic_insights enable row level security;
alter table public.meta_demographic_import_runs enable row level security;
alter table public.meta_demographic_days enable row level security;
alter table public.meta_demographic_page_stage enable row level security;
revoke all on public.meta_demographic_insights,public.meta_demographic_import_runs,public.meta_demographic_days,public.meta_demographic_page_stage from public,anon,authenticated,fruitstand_ai_reader,fruitstand_mcp;
grant select on public.meta_demographic_insights,public.meta_demographic_import_runs,public.meta_demographic_days to fruitstand_ai_reader;
create policy demographic_reader on public.meta_demographic_insights for select to fruitstand_ai_reader using(account_id='33400844' and connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb');
create policy demographic_run_reader on public.meta_demographic_import_runs for select to fruitstand_ai_reader using(connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb');
create policy demographic_day_reader on public.meta_demographic_days for select to fruitstand_ai_reader using(exists(select 1 from public.meta_demographic_import_runs r where r.id=run_id));

create or replace function public.fruitstand_demographic_queue(p_kind text,p_since date,p_until date)
returns text language plpgsql security definer set search_path='' as $$
declare s jsonb; job uuid:=gen_random_uuid(); cid uuid:='1458822c-cbfe-42c0-b00c-6a80c058e7eb';
begin
 if p_kind not in ('age','gender','age_gender') or p_since is null or p_until is null or p_since>p_until or p_until-p_since>365 then raise exception 'Invalid geo range/type'; end if;
 perform pg_advisory_xact_lock(33400844,904);
 select state into s from public.meta_sync_state where connection_id=cid and resource_name='demographic_'||p_kind||'_batch_v1';
 if s is not null and coalesce(s->>'done','false')<>'true' then return 'Existing job preserved; resume or investigate it'; end if;
 insert into public.meta_demographic_import_runs(id,connection_id,breakdown_type,requested_since,requested_until,status,pages_received,rows_upserted,started_at)
 values(job,cid,p_kind,p_since,p_until,'running',0,0,now());
 insert into public.meta_sync_state(connection_id,resource_name,state)
 values(cid,'demographic_'||p_kind||'_batch_v1',jsonb_build_object('job_id',job,'since',p_since,'until',p_until,'day',p_since,'pages',0,'rows',0,'after',null,'done',false,'failures',0))
 on conflict(connection_id,resource_name) do update set state=excluded.state;
 return 'Queued '||p_kind||' '||p_since||' through '||p_until;
end $$;

create or replace function public.fruitstand_demographic_claim(p_kind text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare s jsonb; token uuid:=gen_random_uuid(); cid uuid:='1458822c-cbfe-42c0-b00c-6a80c058e7eb';
begin
 if p_kind not in ('age','gender','age_gender') then raise exception 'Invalid geography'; end if;
 perform pg_advisory_xact_lock(33400844,904);
 select state into s from public.meta_sync_state where connection_id=cid and resource_name='demographic_'||p_kind||'_batch_v1' for update;
 if s is null or s->>'done'='true' or (s->>'failures')::int>=5 or (s->>'lease_until')::timestamptz>now() then return null; end if;
 update public.meta_sync_state set state=s||jsonb_build_object('lease',token,'lease_until',now()+interval '3 minutes','last_attempt',now()) where connection_id=cid and resource_name='demographic_'||p_kind||'_batch_v1';
 return jsonb_build_object('state',s,'lease',token);
end $$;

create or replace function public.fruitstand_demographic_commit(p_kind text,p_lease uuid,p_rows jsonb,p_after text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare s jsonb; job uuid; day date; n integer:=0; pages integer; finished boolean;
 cid uuid:='1458822c-cbfe-42c0-b00c-6a80c058e7eb';
begin
 perform pg_advisory_xact_lock(33400844,904);
 select state into strict s from public.meta_sync_state where connection_id=cid and resource_name='demographic_'||p_kind||'_batch_v1' for update;
 if s->>'lease' is distinct from p_lease::text or s->>'done'='true' then raise exception 'Stale geo lease'; end if;
 if jsonb_typeof(p_rows)<>'array' then raise exception 'Expected row array'; end if;
 job:=(s->>'job_id')::uuid; day:=(s->>'day')::date; pages:=(s->>'pages')::int+1;
 insert into public.meta_demographic_page_stage values(job,pages,p_rows);
 if p_after is null then
  -- One complete day replaces its previous snapshot atomically, including removed rows.
  -- Never expose a partial page set to reporting.
  if exists(select 1 from public.meta_demographic_page_stage t cross join lateral jsonb_array_elements(t.rows) r
    where t.job_id=job and (r->>'date_start' is distinct from day::text or r->>'date_stop' is distinct from day::text
      or r->>'account_id' is distinct from '33400844' or nullif(r->>'attribution_setting','') is null
      or nullif(r->>'account_currency','') is null or nullif(r->>'ad_id','') is null or nullif(r->>'campaign_id','') is null)) then raise exception 'Invalid staged row'; end if;
  if exists(select 1 from public.meta_demographic_page_stage t cross join lateral jsonb_array_elements(t.rows) r where t.job_id=job
    group by r->>'ad_id',r->>'age',r->>'gender',r->>'account_currency',r->>'attribution_setting' having count(*)>1) then raise exception 'Duplicate Meta page identities'; end if;
  delete from public.meta_demographic_insights where connection_id=cid and account_id='33400844' and breakdown_type=p_kind and date_start=day and action_report_time='impression';
  insert into public.meta_demographic_insights(connection_id,account_id,date_start,date_stop,breakdown_type,age,gender,campaign_id,campaign_name,ad_set_id,ad_set_name,ad_id,ad_name,
    spend,impressions,reach,clicks,link_clicks,ctr,cpc,cpm,reported_purchases,attributed_purchase_value,cost_per_purchase,roas,currency,attribution_setting,action_report_time,raw_response,source_run_id)
  select cid,'33400844',day,day,p_kind,r->>'age',r->>'gender',r->>'campaign_id',r->>'campaign_name',r->>'adset_id',r->>'adset_name',r->>'ad_id',r->>'ad_name',
    (r->>'spend')::numeric,(r->>'impressions')::bigint,(r->>'reach')::bigint,(r->>'clicks')::bigint,(r->>'inline_link_clicks')::bigint,
    (r->>'ctr')::numeric,(r->>'cpc')::numeric,(r->>'cpm')::numeric,(r->>'reported_purchases')::numeric,(r->>'attributed_purchase_value')::numeric,
    (r->>'spend')::numeric/nullif((r->>'reported_purchases')::numeric,0),
    (r->>'attributed_purchase_value')::numeric/nullif((r->>'spend')::numeric,0),r->>'account_currency',r->>'attribution_setting','impression',r,job
  from public.meta_demographic_page_stage t cross join lateral jsonb_array_elements(t.rows) r where t.job_id=job;
  get diagnostics n=row_count;
  insert into public.meta_demographic_days(run_id,report_date,rows_saved) values(job,day,n);
  delete from public.meta_demographic_page_stage where job_id=job;
 end if;
 finished:=p_after is null and day=(s->>'until')::date;
 s:=s||jsonb_build_object('pages',pages,'rows',(s->>'rows')::int+n,'after',p_after,'day',case when p_after is null and not finished then day+1 else day end,
   'done',finished,'lease',null,'lease_until',null,'failures',0,'error',null);
 update public.meta_sync_state set state=s where connection_id=cid and resource_name='demographic_'||p_kind||'_batch_v1';
 update public.meta_demographic_import_runs set pages_received=pages,rows_upserted=(s->>'rows')::int,days_processed=(select count(*) from public.meta_demographic_days where run_id=job),status=case when finished then 'imported' else 'running' end,
  completed_at=case when finished then now() else null end,error_message=null where id=job;
 return jsonb_build_object('ok',true,'breakdown_type',p_kind,'state',s);
end $$;

create or replace function public.fruitstand_demographic_error(p_kind text,p_lease uuid,p_error text)
returns void language plpgsql security definer set search_path='' as $$
declare s jsonb;
begin
 perform pg_advisory_xact_lock(33400844,904);
 select state into strict s from public.meta_sync_state where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb' and resource_name='demographic_'||p_kind||'_batch_v1' for update;
 if s->>'lease' is distinct from p_lease::text then return; end if;
 s:=s||jsonb_build_object('lease',null,'lease_until',null,'error',left(p_error,1000),'failures',coalesce((s->>'failures')::int,0)+1);
 update public.meta_sync_state set state=s where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb' and resource_name='demographic_'||p_kind||'_batch_v1';
 update public.meta_demographic_import_runs set retry_count=retry_count+1,error_message=left(p_error,1000),status=case when (s->>'failures')::int>=5 then 'failed' else 'running' end where id=(s->>'job_id')::uuid;
end $$;

revoke all on function public.fruitstand_demographic_queue(text,date,date),public.fruitstand_demographic_claim(text),public.fruitstand_demographic_commit(text,uuid,jsonb,text),public.fruitstand_demographic_error(text,uuid,text) from public,anon,authenticated,fruitstand_ai_reader,fruitstand_mcp;
grant execute on function public.fruitstand_demographic_claim(text),public.fruitstand_demographic_commit(text,uuid,jsonb,text),public.fruitstand_demographic_error(text,uuid,text) to service_role;

commit;
