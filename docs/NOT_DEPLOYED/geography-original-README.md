# Comscore correction — October 2, 2026

Meta's live response explicitly rejects dma and directs us to comscore_market.
Region has fetched one page; no completed-day rows were reported yet.

For the ALREADY INSTALLED system, follow this order:
1. Run geography/04-comscore-upgrade.sql in Supabase SQL Editor. It updates allowed types and RPCs and changes the existing worker to Region + Comscore. It preserves Region state and historical DMA errors. It does not queue new work or enable daily geography refresh.
2. Deploy the updated meta-ads-sync-resumable.ts to meta-ads-sync/index.ts, retaining existing secrets/settings.
3. Run geography/05-start-comscore.sql. The existing six-minute worker picks it up.
4. Inspect meta_geo_import_runs for region and comscore_market; validate 03-verify.sql after completion.
5. After both complete and reconciliation is reviewed, install updated 02-schedule.sql.
6. Deploy updated fruitstand-analysis.ts and refresh ChatGPT tool discovery. geo_type accepts region or comscore_market, never mislabels Comscore as DMA.

The replacement API request has NOT yet been tested against live Meta. Updated code and SQL have local tests only.

---

# Fruitstand geography extension — prepared, not deployed

## Architecture and changed files
- `meta-ads-sync-resumable.ts`: adds geo_region_batch and geo_comscore_market_batch to the existing authenticated importer; leaves legacy routes unchanged. Shared Meta fetch retries and purchase parser.
- `fruitstand-analysis.ts`: adds get_geographic_performance to the same OAuth/allowlist/read-only database MCP.
- `01-geography.sql`: existing geography tables + private temporary page staging + transaction/lease RPCs. No second analytics system.
- `01b-start-backfill.sql`: queues June 1–September 2, 2026, for both independent breakdowns and adds an idle-aware worker using existing Vault auth and pg_cron.
- `02-schedule.sql`: daily geography start after backfill review; leaves existing daily ads/insights scheduler untouched.
- `03-verify.sql`: counts, date coverage, grouped spend/conversion reconciliation and reader privileges.
- `00-inspect-schema.sql`: inspect actual user-created schema before installation.

## Current verification boundary
Existing live reporting on October 2 confirmed normal ads and insights daily runs succeeded; insights requested September 25–October 1 with zero new rows. Existing overall coverage remains 1,202 rows, June 1–September 2.
No admin/deployment/Meta credentials are available in this session. The new SQL, live Meta geography responses, row counts, geographic spend reconciliation, and new MCP discovery have NOT been verified in production. New geographic daily refresh is NOT active. Region/Comscore counts are unknown, not zero.

## Deployment steps
1. In Supabase SQL Editor run `00-inspect-schema.sql`. Migration expects text account/campaign/geography identifiers; numeric metrics; JSONB raw_response; nullable reach/actions/action_values/purchase_roas; and run statuses running/succeeded/failed. Confirm these against results. Existing required columns without defaults may require adaptation. Keep your exact schema; do not recreate tables.
2. Run `01-geography.sql`. It is transactional. On any error stop and share the error plus schema output. It enables RLS, creates SELECT policies for the existing reader role, adds a job UUID column to the existing run table, and creates service-role-only page RPCs.
3. Supabase Edge Functions → meta-ads-sync → Code: replace with updated `meta-ads-sync-resumable.ts`, deploy using existing secrets/settings. Do not paste secrets into chat. Keep the existing custom trigger authentication.
4. Run `01b-start-backfill.sql`. Two independent GET requests use breakdowns=region and breakdowns=comscore_market, respectively. One page per type per worker tick. Inspect errors after the first tick. Do not wait hours on an unsupported DMA response.
5. Run `03-verify.sql` as jobs progress and after both succeed. Completion means every requested day was fetched, not every date has a row. Expected initial dates June 1–September 2; investigate missing/extra groups and spend differences. Repeat reconciliation for June and the full range by editing both date filters identically. Geographic spend can differ; no forced balancing is implemented.
6. Inspect source_rows actions versus parsed metrics, including nulls. CPA/ROAS with partial missing conversion data remain incomplete. Do not use such data for budget recommendations without explaining the limitation.
7. Only after both backfills succeed and reconciliation is acceptable, run `02-schedule.sql`. Daily start 09:15 UTC; worker at minutes 3,9,...57; unfinished jobs are preserved. It refreshes seven completed days and catches up gaps. Source timezone is the existing America/New_York account convention. New empty days replace old rows atomically.
8. Deploy updated `fruitstand-analysis.ts` to the existing fruitstand-analysis function. Keep OAuth middleware, reader database URL, user allowlist, gateway settings. In ChatGPT refresh the Fruitstand Analysis connection and start a new chat. Confirm get_geographic_performance is listed and call it for both types, since 2026-08-15 until 2026-09-02. A successful login alone is not verification.
9. Verify reader SELECT=true and INSERT/UPDATE/DELETE=false with `03-verify.sql`. Check next day's run completion and date range before considering unattended refresh verified.

## Metric and geography decisions
- Ad-level source requests preserve per-ad-set unified attribution; campaign totals are grouped by currency, attribution_setting, and impression report time. Missing attribution/currency is a hard error, never silently assigned a default.
- Same purchase precedence as existing importer: omni_purchase, then purchase, then offsite_conversion.fb_pixel_purchase. No double summing action aliases. Missing remains null; explicit zero remains zero.
- Campaign reach is null because ad-level reach is not additive. Each original ad's reach/actions/action_values/purchase_roas is retained in raw_response.source_rows. Top-level action arrays/ROAS are null, rather than misrepresenting arrays or averaging ROAS. Report ROAS is summed value / summed spend.
- Scope is all geographies returned by Meta, without a US filter. This supports equivalent account-wide reconciliation. A region label alone is not proof of US membership. Do not call results US-only. A verified country dimension/filter would be a follow-up before US-only recommendations.
- Meta rejected DMA in the live test. New imports explicitly use comscore_market; historical DMA runs are preserved. No conversion or relabeling of DMA data occurs.
- Some geographic conversion metrics may be absent or rejected. Requests fail visibly on unsupported combinations; no silent field-dropping. Five consecutive failed worker attempts suspend that geography. Inspect/fix the underlying error before resetting its state.failures to 0.
- Each day is committed atomically after all pages, with lease tokens preventing concurrent/stale commits. Successful replay of the same date range replaces the snapshot rather than duplicating. Empty completed days delete the prior day's matching geography snapshot. Page staging is deleted after commit; original rows remain in snapshot evidence. Run row counts are rows written, not distinct lifetime rows.
- Existing meta_geo_performance view is left untouched because its actual definition is unavailable. The MCP queries base rows directly to guarantee attribution grouping.

## Rollback / suspend
To stop only new automatic geography calls:
```sql
select cron.alter_job(job_id:=jobid,active:=false)
from cron.job where jobname in ('fruitstand-geo-worker','fruitstand-geo-daily-start');
```
Existing ads, creatives, and insights schedules are unaffected. Prior importer/reporting versions are included in this package. Keep geography rows for investigation; do not drop existing tables.

## Local test evidence
`node geography/tests/importer.cjs` passed mocked Meta request/response tests: independent breakdowns, same purchase precedence, explicit zero versus null, cursor handling, wrong account/date and missing attribution rejection.
`node geography/tests/database.cjs` passed using PGlite (actual PostgreSQL engine): migration on a representative schema, atomic page/day commits, exclusive/stale leases, incompatible attribution separation, null-aware aggregation, reruns, empty-day replacement, retry ceiling, scheduler preflight/catch-up, reader grants and RPC denial. pg_cron, pg_net and Vault are test shims; production scheduling/network calls are not tested by these fixtures.
Both updated TypeScript files pass esbuild syntax compilation; this is not a full Deno dependency/type check.
To reproduce from the package root: `npm install --prefix geography`, then `npm test --prefix geography`.
The fixture schema is representative, not a fetched copy of production; run the schema inspection first.
