-- NOT DEPLOYED: archived extension revision; not part of the verified production baseline.
-- Read-only checks. Run after backfill, and again after daily refresh.
select geo_type,count(*) as rows,min(date_start) as first_date,max(date_stop) as last_date,
 count(*) filter(where reported_purchases is null) as missing_purchases,
 count(*) filter(where attributed_purchase_value is null) as missing_values
from public.meta_geo_insights where account_id::text='33400844' group by geo_type;
select * from public.meta_geo_import_runs order by started_at desc limit 10;
-- Each geography is a separate partition; NEVER sum region + Comscore market together.
with geo as (
 select geo_type,campaign_id::text,currency,attribution_setting,action_report_time,
 sum(spend) spend,sum(reported_purchases) purchases,sum(attributed_purchase_value) value
 from public.meta_geo_insights where account_id::text='33400844' and date_start between '2026-08-15' and '2026-09-02'
 group by geo_type,campaign_id,currency,attribution_setting,action_report_time
), baseline as (
 select campaign_id,currency,attribution_setting,action_report_time,sum(spend) spend,
 sum(reported_purchases) purchases,sum(attributed_purchase_value) value
 from public.ai_campaign_daily where ad_account_id='33400844' and report_date between '2026-08-15' and '2026-09-02'
 group by campaign_id,currency,attribution_setting,action_report_time
), expected as (select g.geo_type,b.* from baseline b cross join (values('region'),('comscore_market')) g(geo_type))
select coalesce(g.geo_type,b.geo_type) geo_type,coalesce(g.campaign_id,b.campaign_id) campaign_id,
 coalesce(g.currency,b.currency) currency,coalesce(g.attribution_setting,b.attribution_setting) attribution_setting,
 coalesce(g.action_report_time,b.action_report_time) action_report_time,
 b.spend baseline_spend,g.spend geo_spend,g.spend-b.spend spend_difference,
 100*(g.spend-b.spend)/nullif(b.spend,0) difference_percent,
 b.purchases baseline_purchases,g.purchases geo_purchases,b.value baseline_value,g.value geo_value
from geo g full join expected b on g.geo_type=b.geo_type and g.campaign_id=b.campaign_id
 and g.currency is not distinct from b.currency and g.attribution_setting is not distinct from b.attribution_setting
 and g.action_report_time is not distinct from b.action_report_time
order by 1,2;
-- Review original actions and parsed values on both non-null and missing rows.
select geo_type,campaign_id,date_start,reported_purchases,attributed_purchase_value,raw_response
from public.meta_geo_insights where account_id::text='33400844' order by geo_type,date_start desc limit 20;
-- Permission check is against the actual reader role, not merely tool annotations.
select has_table_privilege('fruitstand_mcp','public.meta_geo_insights','SELECT') can_read,
 has_table_privilege('fruitstand_mcp','public.meta_geo_insights','INSERT') can_insert,
 has_table_privilege('fruitstand_mcp','public.meta_geo_insights','UPDATE') can_update,
 has_table_privilege('fruitstand_mcp','public.meta_geo_insights','DELETE') can_delete;
