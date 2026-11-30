-- NOT DEPLOYED: archived extension revision; not part of the verified production baseline.
-- Run before migration; share results if installation reports incompatibility.
select table_name,column_name,data_type,is_nullable,column_default
from information_schema.columns where table_schema='public' and table_name in ('meta_geo_insights','meta_geo_import_runs') order by table_name,ordinal_position;
select tablename,indexname,indexdef from pg_indexes where schemaname='public' and tablename in ('meta_geo_insights','meta_geo_import_runs');
select conrelid::regclass table_name,conname,pg_get_constraintdef(oid) definition from pg_constraint where conrelid in ('public.meta_geo_insights'::regclass,'public.meta_geo_import_runs'::regclass);
select pg_get_viewdef('public.meta_geo_performance'::regclass,true);
