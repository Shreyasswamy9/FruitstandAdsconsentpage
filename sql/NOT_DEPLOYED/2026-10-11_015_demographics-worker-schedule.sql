-- NOT DEPLOYED: archived extension revision; not part of the verified production baseline.
-- Install AFTER schema/reporting and importer deployment. Does not alter existing jobs.
begin;
create function public.fruitstand_demographic_worker() returns void language plpgsql security definer set search_path='' as $$
declare kind text; secret text;
begin
 perform pg_advisory_xact_lock(33400844,905);
 select substring(resource_name from 13 for length(resource_name)-21) into kind from public.meta_sync_state
 where connection_id='1458822c-cbfe-42c0-b00c-6a80c058e7eb' and resource_name in ('demographic_age_batch_v1','demographic_gender_batch_v1','demographic_age_gender_batch_v1')
 and state->>'done'='false' and coalesce((state->>'failures')::int,0)<5 and coalesce((state->>'lease_until')::timestamptz,'-infinity')<now()
 order by coalesce((state->>'last_attempt')::timestamptz,'-infinity'),resource_name limit 1;
 if kind is null then return; end if;
 select decrypted_secret into strict secret from vault.decrypted_secrets where name='fruitstand_sync_trigger';
 perform net.http_post(url:='https://jktpfzxxvaernnpxeyqt.supabase.co/functions/v1/meta-ads-sync',headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||secret),body:=jsonb_build_object('mode','demographic_'||kind||'_batch'),timeout_milliseconds:=120000);
end $$;
revoke all on function public.fruitstand_demographic_worker() from public,anon,authenticated,service_role,fruitstand_ai_reader,fruitstand_mcp;
select cron.schedule('fruitstand-demographic-worker','* * * * *','select public.fruitstand_demographic_worker();');
select public.fruitstand_demographic_queue('age','2026-06-01','2026-10-10');
select public.fruitstand_demographic_queue('gender','2026-06-01','2026-10-10');
select public.fruitstand_demographic_queue('age_gender','2026-06-01','2026-10-10');
commit;
