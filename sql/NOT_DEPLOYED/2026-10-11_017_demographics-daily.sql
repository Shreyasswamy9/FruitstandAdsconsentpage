-- NOT DEPLOYED: archived extension revision; not part of the verified production baseline.
-- Only install after reviewing verify.sql and purchase parsing/source comparisons.
begin;
do $$ declare k text;r public.meta_demographic_import_runs; begin
 foreach k in array array['age','gender','age_gender'] loop
 select * into strict r from public.meta_demographic_import_runs where breakdown_type=k order by started_at desc limit 1;
 if r.status<>'imported' or r.days_processed<>r.requested_until-r.requested_since+1 then raise exception 'Incomplete % backfill',k; end if;
 if not exists(select 1 from public.fruitstand_demographic_reconcile(k,r.requested_since,r.requested_until)) or exists(select 1 from public.fruitstand_demographic_reconcile(k,r.requested_since,r.requested_until) where not spend_pass) then raise exception 'Spend reconciliation failed for %; investigate before daily activation',k; end if;
 update public.meta_demographic_import_runs set validation_status='passed',validated_at=now(),validation_details='{"spend_tolerance":"max USD 0.05 or 0.1% per campaign/day/group","manual_purchase_review_required":true}' where id=r.id;
 end loop;
end $$;
create function public.fruitstand_demographic_daily_start() returns text language plpgsql security definer set search_path='' as $$
declare k text;s jsonb;last_day date:=(now() at time zone 'America/New_York')::date-1;
begin
 perform pg_advisory_xact_lock(33400844,904);
 foreach k in array array['age','gender','age_gender'] loop
 if not exists(select 1 from public.meta_demographic_import_runs where breakdown_type=k and validation_status='passed') then raise exception 'Validate backfill first'; end if;
 select state into s from public.meta_sync_state where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb' and resource_name='demographic_'||k||'_batch_v1';
 if s->>'done'='true' and (s->>'until')::date<last_day then perform public.fruitstand_demographic_queue(k,least(last_day-6,(s->>'until')::date),last_day); end if;
 end loop;
 return 'Demographic daily refresh checked; unfinished jobs preserved';
end $$;
revoke all on function public.fruitstand_demographic_daily_start() from public,anon,authenticated,service_role,fruitstand_ai_reader,fruitstand_mcp;
select cron.schedule('fruitstand-demographic-daily','30 9 * * *','select public.fruitstand_demographic_daily_start();');
commit;
