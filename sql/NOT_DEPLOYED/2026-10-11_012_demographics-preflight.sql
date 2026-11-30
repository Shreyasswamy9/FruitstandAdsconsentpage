-- NOT DEPLOYED: archived extension revision; not part of the verified production baseline.
-- Run first. Any existing demographic object needs inspection before schema.sql.
select to_regclass('public.meta_demographic_insights') insights,to_regclass('public.meta_demographic_import_runs') runs,to_regclass('public.meta_demographic_performance') reporting;
select table_name,column_name,data_type from information_schema.columns where table_schema='public' and table_name like 'meta_demographic%' order by table_name,ordinal_position;
select resource_name,state->>'day' processing_date,state->>'done' done,state->>'error' error from public.meta_sync_state where resource_name like 'demographic_%';
