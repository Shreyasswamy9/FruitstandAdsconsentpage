# SQL inventory and deployment status

Dates are source/package dates; ordering is setup/dependency order, not a complete audited execution log.

| File | Status | Purpose |
| --- | --- | --- |
| `2026-09-10_001_fruitstand_ads_intelligence_v1.sql` | Known historical baseline; not a fresh database audit | Initial operational tables, RLS and reader grants |
| `2026-09-15_002_fruitstand-reporting-views.sql` | Known historical baseline; not a fresh database audit | Daily reporting/import-status views |
| `2026-09-15_003_fruitstand-mcp-login.sql` | Known historical baseline; not a fresh database audit | Dedicated MCP reader login (placeholder password only) |
| `2026-09-16_004_fruitstand-daily-refresh.sql` | Known historical baseline; not a fresh database audit | Daily ad/insights refresh schedule |
| `NOT_DEPLOYED/2026-10-02_005_geography-inspect-schema.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-02_006_geography-migration.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-02_007_geography-start-backfill.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-02_008_geography-comscore-upgrade.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-02_009_geography-start-comscore.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-02_010_geography-verify.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-02_011_geography-daily-schedule.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-11_012_demographics-preflight.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-11_013_demographics-schema.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-11_014_demographics-reporting.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-11_015_demographics-worker-schedule.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-11_016_demographics-verify.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |
| `NOT_DEPLOYED/2026-10-11_017_demographics-daily.sql` | **NOT DEPLOYED packaged revision** | Optional extension; follow its README and inspect live state first |

The 006 geography migration already contains the later Comscore-aware code in the saved corrected package. The 008 upgrade overlaps it because it was intended for an already-installed earlier geography revision; do not blindly run both on an unknown database.

The original user-created geography table/view DDL and any inline dashboard-only SQL are unavailable. No replacement schema or fictional applied dates were fabricated.
