-- Fruitstand Analysis v2: one read-only reporting view with the full metric set.
-- Same row filter as ai_ad_daily (ad level, single day, no breakdowns), so it is 1:1 with ai_ad_daily.
-- Additive only: no existing object is changed. Granted to the reader role only.

create or replace view public.ai_ad_daily_full
with (security_invoker = true) as
select
  i.ad_account_id,
  i.date_start                              as report_date,
  i.campaign_id,
  i.campaign_name,
  i.ad_set_id,
  i.ad_set_name,
  i.ad_id,
  i.ad_name,
  i.currency,
  i.attribution_setting,
  r.metadata ->> 'action_report_time'       as action_report_time,
  i.objective,
  i.optimization_goal,
  i.spend,
  i.impressions,
  i.reach,                                  -- ad/day reach: NOT additive across ads or days
  i.frequency,
  i.clicks                                  as all_clicks,
  i.unique_clicks,
  i.inline_link_clicks                      as link_clicks,
  i.outbound_clicks,
  i.landing_page_views,
  i.content_views,
  i.adds_to_cart,
  i.checkouts_initiated,
  i.purchases                               as reported_purchases,
  i.purchase_value                          as attributed_purchase_value,
  i.leads,
  (select sum((x ->> 'value')::numeric)
     from jsonb_array_elements(i.actions) x
    where x ->> 'action_type' = 'video_view') as video_3s_views,
  a.creative_id,
  a.status                                  as ad_status,
  a.effective_status                        as ad_effective_status,
  a.meta_created_time                       as ad_created_time,
  i.fetched_at
from public.meta_insights_daily i
left join public.meta_ads a       on a.ad_id = i.ad_id
left join public.meta_sync_runs r on r.id = i.source_sync_run_id
where i.level = 'ad'
  and i.date_start = i.date_stop
  and i.breakdowns = '{}'::jsonb;

comment on view public.ai_ad_daily_full is
  'Fruitstand Analysis v2: ad/day metrics incl. funnel, reach/frequency, video views. Reach is not additive.';

revoke all on public.ai_ad_daily_full from anon, authenticated;
grant select on public.ai_ad_daily_full to fruitstand_ai_reader;
