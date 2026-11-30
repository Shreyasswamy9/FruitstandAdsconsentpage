-- NOT DEPLOYED: archived extension revision; not part of the verified production baseline.
begin;
-- Keep dates/campaigns available for filtering; never sum reach across ads/days.
create view public.meta_demographic_performance with(security_invoker=true) as
select connection_id,account_id,date_start,breakdown_type,age,gender,campaign_id,currency,attribution_setting,action_report_time,
 sum(spend) spend,sum(impressions) impressions,sum(clicks) clicks,sum(link_clicks) link_clicks,
 sum(reported_purchases) purchases,sum(attributed_purchase_value) purchase_value,
 sum(spend)/nullif(sum(reported_purchases),0) cpa,sum(attributed_purchase_value)/nullif(sum(spend),0) roas,
 100*sum(clicks)::numeric/nullif(sum(impressions),0) ctr,
 count(*) filter(where reported_purchases is null) missing_purchase_rows,
 count(*) filter(where attributed_purchase_value is null) missing_value_rows
from public.meta_demographic_insights group by connection_id,account_id,date_start,breakdown_type,age,gender,campaign_id,currency,attribution_setting,action_report_time;
revoke all on public.meta_demographic_performance from public,anon,authenticated;
grant select on public.meta_demographic_performance to fruitstand_ai_reader;
-- Compare EACH breakdown independently against the equivalent campaign/day groups.
create function public.fruitstand_demographic_reconcile(p_kind text,p_since date,p_until date)
returns table(report_date date,campaign_id text,currency text,attribution_setting text,action_report_time text,baseline_spend numeric,demographic_spend numeric,spend_difference numeric,spend_pass boolean)
language sql stable security invoker set search_path='' as $$
 with b as (select report_date,campaign_id,currency,attribution_setting,action_report_time,sum(spend) spend
 from public.ai_campaign_daily where ad_account_id='33400844' and report_date between p_since and p_until
 group by 1,2,3,4,5),d as(select date_start report_date,campaign_id,currency,attribution_setting,action_report_time,sum(spend) spend
 from public.meta_demographic_insights where account_id='33400844' and breakdown_type=p_kind and date_start between p_since and p_until group by 1,2,3,4,5)
 select coalesce(b.report_date,d.report_date),coalesce(b.campaign_id,d.campaign_id),coalesce(b.currency,d.currency),coalesce(b.attribution_setting,d.attribution_setting),coalesce(b.action_report_time,d.action_report_time),b.spend,d.spend,d.spend-b.spend,
 b.spend is not null and d.spend is not null and abs(d.spend-b.spend)<=greatest(0.05,abs(b.spend)*0.001)
 from b full join d on b.report_date=d.report_date and b.campaign_id=d.campaign_id and b.currency=d.currency and b.attribution_setting is not distinct from d.attribution_setting and b.action_report_time=d.action_report_time;
$$;
revoke all on function public.fruitstand_demographic_reconcile(text,date,date) from public,anon,authenticated;
grant execute on function public.fruitstand_demographic_reconcile(text,date,date) to fruitstand_ai_reader;
commit;
