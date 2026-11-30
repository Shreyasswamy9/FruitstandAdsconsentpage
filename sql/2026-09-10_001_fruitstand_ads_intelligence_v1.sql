begin;

-- Fruitstand Ads Intelligence v1
-- All operational tables remain in public for simple Supabase server access.
-- Browser-facing roles receive no privileges. The ingestion service writes with
-- service_role; the future AI/MCP connection uses a SELECT-only database role.

create role fruitstand_ai_reader nologin;

alter default privileges for role postgres in schema public
  revoke select, insert, update, delete, truncate, references, trigger
  on tables from anon, authenticated;
alter default privileges for role postgres in schema public
  revoke usage, select, update on sequences from anon, authenticated;
alter default privileges for role postgres in schema public
  revoke execute on functions from public, anon, authenticated;

create table public.meta_connections (
  id uuid primary key default gen_random_uuid(),
  connection_name text not null unique,
  business_portfolio_id text not null,
  ad_account_id text not null unique,
  api_version text,
  currency text,
  timezone_name text,
  timezone_offset_hours numeric(5,2),
  account_status integer,
  is_active boolean not null default true,
  last_successful_sync_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint meta_connections_account_format
    check (ad_account_id ~ '^[0-9]+$'),
  constraint meta_connections_portfolio_format
    check (business_portfolio_id ~ '^[0-9]+$')
);

comment on table public.meta_connections is
  'Non-secret Meta connection metadata. Never store access tokens here.';

create table public.meta_sync_runs (
  id uuid primary key default gen_random_uuid(),
  connection_id uuid not null references public.meta_connections(id),
  sync_type text not null,
  status text not null default 'running',
  requested_since date,
  requested_until date,
  api_version text,
  started_at timestamptz not null default now(),
  completed_at timestamptz,
  rows_received bigint not null default 0,
  rows_upserted bigint not null default 0,
  pages_received integer not null default 0,
  retry_count integer not null default 0,
  error_code text,
  error_message text,
  metadata jsonb not null default '{}'::jsonb,
  constraint meta_sync_runs_type_check check (
    sync_type in ('bootstrap', 'objects', 'insights', 'reconciliation')
  ),
  constraint meta_sync_runs_status_check check (
    status in ('running', 'succeeded', 'partial', 'failed')
  ),
  constraint meta_sync_runs_date_check check (
    requested_since is null or requested_until is null
    or requested_since <= requested_until
  ),
  constraint meta_sync_runs_counts_check check (
    rows_received >= 0 and rows_upserted >= 0
    and pages_received >= 0 and retry_count >= 0
  )
);

create table public.meta_raw_api_pages (
  id bigint generated always as identity primary key,
  sync_run_id uuid not null references public.meta_sync_runs(id) on delete cascade,
  endpoint text not null,
  request_params jsonb not null default '{}'::jsonb,
  response_payload jsonb not null,
  response_headers jsonb not null default '{}'::jsonb,
  page_number integer not null,
  fetched_at timestamptz not null default now(),
  payload_sha256 text,
  constraint meta_raw_api_pages_page_check check (page_number > 0),
  unique (sync_run_id, endpoint, page_number)
);

comment on table public.meta_raw_api_pages is
  'Immutable evidence returned by Meta. Secrets and access tokens must be stripped before insert.';

create table public.meta_campaigns (
  campaign_id text primary key,
  ad_account_id text not null,
  name text not null,
  objective text,
  status text,
  effective_status text,
  buying_type text,
  special_ad_categories jsonb not null default '[]'::jsonb,
  daily_budget numeric(20,4),
  lifetime_budget numeric(20,4),
  start_time timestamptz,
  stop_time timestamptz,
  meta_created_time timestamptz,
  meta_updated_time timestamptz,
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  raw_payload jsonb not null default '{}'::jsonb,
  constraint meta_campaigns_id_format check (campaign_id ~ '^[0-9]+$'),
  constraint meta_campaigns_account_format check (ad_account_id ~ '^[0-9]+$')
);

create table public.meta_ad_sets (
  ad_set_id text primary key,
  campaign_id text not null references public.meta_campaigns(campaign_id),
  ad_account_id text not null,
  name text not null,
  status text,
  effective_status text,
  optimization_goal text,
  billing_event text,
  bid_strategy text,
  daily_budget numeric(20,4),
  lifetime_budget numeric(20,4),
  budget_remaining numeric(20,4),
  promoted_object jsonb not null default '{}'::jsonb,
  targeting jsonb not null default '{}'::jsonb,
  attribution_spec jsonb not null default '[]'::jsonb,
  start_time timestamptz,
  end_time timestamptz,
  meta_created_time timestamptz,
  meta_updated_time timestamptz,
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  raw_payload jsonb not null default '{}'::jsonb,
  constraint meta_ad_sets_id_format check (ad_set_id ~ '^[0-9]+$'),
  constraint meta_ad_sets_account_format check (ad_account_id ~ '^[0-9]+$')
);

create table public.meta_creatives (
  creative_id text primary key,
  ad_account_id text not null,
  name text,
  title text,
  body text,
  call_to_action_type text,
  link_url text,
  image_url text,
  thumbnail_url text,
  video_id text,
  instagram_permalink_url text,
  object_story_id text,
  object_story_spec jsonb not null default '{}'::jsonb,
  asset_feed_spec jsonb not null default '{}'::jsonb,
  degrees_of_freedom_spec jsonb not null default '{}'::jsonb,
  url_tags text,
  meta_created_time timestamptz,
  meta_updated_time timestamptz,
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  raw_payload jsonb not null default '{}'::jsonb,
  constraint meta_creatives_id_format check (creative_id ~ '^[0-9]+$'),
  constraint meta_creatives_account_format check (ad_account_id ~ '^[0-9]+$')
);

create table public.meta_ads (
  ad_id text primary key,
  ad_set_id text not null references public.meta_ad_sets(ad_set_id),
  campaign_id text not null references public.meta_campaigns(campaign_id),
  creative_id text references public.meta_creatives(creative_id),
  ad_account_id text not null,
  name text not null,
  status text,
  effective_status text,
  bid_amount numeric(20,4),
  meta_created_time timestamptz,
  meta_updated_time timestamptz,
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  raw_payload jsonb not null default '{}'::jsonb,
  constraint meta_ads_id_format check (ad_id ~ '^[0-9]+$'),
  constraint meta_ads_account_format check (ad_account_id ~ '^[0-9]+$')
);

create table public.meta_insights_daily (
  id bigint generated always as identity primary key,
  natural_key text not null,
  ad_account_id text not null,
  level text not null,
  date_start date not null,
  date_stop date not null,
  campaign_id text,
  ad_set_id text,
  ad_id text,
  campaign_name text,
  ad_set_name text,
  ad_name text,
  objective text,
  optimization_goal text,
  attribution_setting text not null default '',
  breakdowns jsonb not null default '{}'::jsonb,
  currency text,
  impressions bigint not null default 0,
  reach bigint not null default 0,
  frequency numeric(20,6),
  spend numeric(20,4) not null default 0,
  clicks bigint not null default 0,
  unique_clicks bigint,
  inline_link_clicks bigint,
  outbound_clicks numeric(20,4),
  landing_page_views numeric(20,4),
  content_views numeric(20,4),
  adds_to_cart numeric(20,4),
  checkouts_initiated numeric(20,4),
  purchases numeric(20,4),
  purchase_value numeric(20,4),
  leads numeric(20,4),
  ctr numeric(20,6),
  cpc numeric(20,6),
  cpm numeric(20,6),
  cpp numeric(20,6),
  cost_per_inline_link_click numeric(20,6),
  cost_per_landing_page_view numeric(20,6),
  actions jsonb not null default '[]'::jsonb,
  action_values jsonb not null default '[]'::jsonb,
  cost_per_action_type jsonb not null default '[]'::jsonb,
  conversions jsonb not null default '[]'::jsonb,
  conversion_values jsonb not null default '[]'::jsonb,
  raw_payload jsonb not null default '{}'::jsonb,
  source_sync_run_id uuid references public.meta_sync_runs(id),
  fetched_at timestamptz not null default now(),
  constraint meta_insights_daily_level_check check (
    level in ('account', 'campaign', 'adset', 'ad')
  ),
  constraint meta_insights_daily_date_check check (
    date_start <= date_stop
  ),
  constraint meta_insights_daily_nonnegative_check check (
    impressions >= 0 and reach >= 0 and spend >= 0 and clicks >= 0
  ),
  constraint meta_insights_daily_object_check check (
    (level = 'account' and campaign_id is null and ad_set_id is null and ad_id is null)
    or (level = 'campaign' and campaign_id is not null and ad_set_id is null and ad_id is null)
    or (level = 'adset' and campaign_id is not null and ad_set_id is not null and ad_id is null)
    or (level = 'ad' and campaign_id is not null and ad_set_id is not null and ad_id is not null)
  )
);

create unique index meta_insights_daily_natural_key
  on public.meta_insights_daily (
    ad_account_id,
    level,
    date_start,
    date_stop,
    coalesce(campaign_id, ''),
    coalesce(ad_set_id, ''),
    coalesce(ad_id, ''),
    attribution_setting,
    breakdowns
  );
create unique index meta_insights_daily_natural_key_v2
  on public.meta_insights_daily (natural_key);

create table public.meta_data_quality_checks (
  id bigint generated always as identity primary key,
  sync_run_id uuid references public.meta_sync_runs(id) on delete cascade,
  check_name text not null,
  severity text not null,
  status text not null,
  entity_type text,
  entity_id text,
  date_start date,
  date_stop date,
  expected_value numeric,
  actual_value numeric,
  difference numeric,
  tolerance numeric,
  details jsonb not null default '{}'::jsonb,
  checked_at timestamptz not null default now(),
  constraint meta_dq_severity_check check (
    severity in ('info', 'warning', 'error')
  ),
  constraint meta_dq_status_check check (
    status in ('passed', 'failed', 'skipped')
  )
);

create table public.meta_sync_state (
  connection_id uuid not null references public.meta_connections(id),
  resource_name text not null,
  watermark timestamptz,
  cursor_value text,
  state jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (connection_id, resource_name)
);

create index meta_sync_runs_connection_started_idx
  on public.meta_sync_runs (connection_id, started_at desc);
create index meta_campaigns_account_idx
  on public.meta_campaigns (ad_account_id);
create index meta_ad_sets_campaign_idx
  on public.meta_ad_sets (campaign_id);
create index meta_ads_ad_set_idx
  on public.meta_ads (ad_set_id);
create index meta_ads_campaign_idx
  on public.meta_ads (campaign_id);
create index meta_ads_creative_idx
  on public.meta_ads (creative_id);
create index meta_insights_daily_date_idx
  on public.meta_insights_daily (date_start desc, level);
create index meta_insights_daily_sync_run_idx
  on public.meta_insights_daily (source_sync_run_id)
  where source_sync_run_id is not null;
create index meta_insights_daily_campaign_idx
  on public.meta_insights_daily (campaign_id, date_start desc)
  where campaign_id is not null;
create index meta_insights_daily_ad_set_idx
  on public.meta_insights_daily (ad_set_id, date_start desc)
  where ad_set_id is not null;
create index meta_insights_daily_ad_idx
  on public.meta_insights_daily (ad_id, date_start desc)
  where ad_id is not null;
create index meta_raw_api_pages_sync_idx
  on public.meta_raw_api_pages (sync_run_id, page_number);
create index meta_dq_sync_status_idx
  on public.meta_data_quality_checks (sync_run_id, status, severity);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

revoke all on function public.set_updated_at() from public, anon, authenticated;

create trigger meta_connections_set_updated_at
before update on public.meta_connections
for each row execute function public.set_updated_at();

create trigger meta_sync_state_set_updated_at
before update on public.meta_sync_state
for each row execute function public.set_updated_at();

create view public.meta_performance_daily
with (security_invoker = true)
as
select
  i.*,
  case when i.spend > 0 then i.purchase_value / i.spend end as purchase_roas,
  case when i.purchases > 0 then i.spend / i.purchases end as cost_per_purchase,
  case when i.impressions > 0 then (i.inline_link_clicks::numeric / i.impressions) * 100 end
    as link_ctr_calculated,
  case when i.landing_page_views > 0 then i.spend / i.landing_page_views end
    as cost_per_landing_page_view_calculated
from public.meta_insights_daily i;

comment on view public.meta_performance_daily is
  'Read-only analysis view with calculated ROAS, CPA, link CTR, and landing-page-view cost.';

do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'meta_connections', 'meta_sync_runs', 'meta_raw_api_pages',
    'meta_campaigns', 'meta_ad_sets', 'meta_creatives', 'meta_ads',
    'meta_insights_daily', 'meta_data_quality_checks', 'meta_sync_state'
  ]
  loop
    execute format('alter table public.%I enable row level security', table_name);
    execute format('revoke all on table public.%I from anon, authenticated', table_name);
    execute format('grant all on table public.%I to service_role', table_name);
    execute format('grant select on table public.%I to fruitstand_ai_reader', table_name);
    execute format(
      'create policy fruitstand_ai_read on public.%I for select to fruitstand_ai_reader using (true)',
      table_name
    );
  end loop;
end $$;

revoke all on table public.meta_performance_daily from anon, authenticated;
grant select on table public.meta_performance_daily to service_role, fruitstand_ai_reader;
grant usage, select on all sequences in schema public to service_role;
grant usage, select on all sequences in schema public to fruitstand_ai_reader;
grant usage on schema public to fruitstand_ai_reader;

alter default privileges for role postgres in schema public
  grant select on tables to fruitstand_ai_reader;
alter default privileges for role postgres in schema public
  grant all on tables to service_role;
alter default privileges for role postgres in schema public
  grant usage, select on sequences to service_role;

insert into public.meta_connections (
  connection_name,
  business_portfolio_id,
  ad_account_id
)
values (
  'Fruitstand Meta Ads',
  '113218384450491',
  '33400844'
);

commit;
