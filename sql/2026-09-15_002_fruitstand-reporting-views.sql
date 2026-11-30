begin;

create or replace view public.ai_ad_daily
with (security_invoker = true) as
select
  i.ad_account_id, i.date_start as report_date,
  i.campaign_id, i.campaign_name, i.ad_set_id, i.ad_set_name,
  i.ad_id, i.ad_name, i.currency, i.attribution_setting,
  r.metadata->>'action_report_time' as action_report_time,
  i.spend, i.impressions, i.clicks as all_clicks,
  i.inline_link_clicks as link_clicks,
  i.purchases as reported_purchases,
  i.purchase_value as attributed_purchase_value,
  a.creative_id, c.title as creative_title, c.body as creative_body,
  i.fetched_at
from public.meta_insights_daily i
left join public.meta_ads a on a.ad_id = i.ad_id
left join public.meta_creatives c on c.creative_id = a.creative_id
left join public.meta_sync_runs r on r.id = i.source_sync_run_id
where i.level = 'ad'
  and i.date_start = i.date_stop
  and i.breakdowns = '{}'::jsonb;

comment on view public.ai_ad_daily is
'Daily ad metrics. Creative text is the current saved version, not a historical snapshot. Null purchase metrics mean absent in the response.';

create or replace view public.ai_campaign_daily
with (security_invoker = true) as
select
  ad_account_id, report_date, campaign_id,
  max(campaign_name) as campaign_name,
  currency, attribution_setting, action_report_time,
  sum(spend) as spend,
  sum(impressions) as impressions,
  sum(all_clicks) as all_clicks,
  sum(link_clicks) as link_clicks,
  sum(reported_purchases) as reported_purchases,
  sum(attributed_purchase_value) as attributed_purchase_value,
  count(*) as ad_rows,
  count(*) filter (where reported_purchases is null)
    as rows_without_purchase_metric,
  max(fetched_at) as latest_fetch_at
from public.ai_ad_daily
group by ad_account_id, report_date, campaign_id,
  currency, attribution_setting, action_report_time;

create or replace view public.ai_import_status
with (security_invoker = true) as
select
  s.connection_id, s.resource_name,
  coalesce((s.state->>'done')::boolean, false) as complete,
  r.requested_since, r.requested_until,
  s.state->>'day' as processing_date,
  r.status, r.pages_received, r.rows_upserted,
  r.started_at, r.completed_at, s.updated_at,
  r.metadata->>'timezone' as account_timezone,
  r.metadata->>'partial_date' as partial_date,
  (r.error_message is not null) as has_error
from public.meta_sync_state s
left join public.meta_sync_runs r
  on r.id::text = s.state->>'run_id'
where s.resource_name in
  ('creative_batch_v1', 'ads_batch_v1', 'insights_batch_v1');

revoke all on public.ai_ad_daily,
  public.ai_campaign_daily, public.ai_import_status
from public, anon, authenticated;

grant select on public.ai_ad_daily,
  public.ai_campaign_daily, public.ai_import_status
to fruitstand_ai_reader, service_role;

commit;

select resource_name, complete, requested_since, requested_until,
  processing_date, rows_upserted, has_error
from public.ai_import_status;
