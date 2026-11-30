# Fruitstand Analysis source handoff

Prepared November 30, 2026 for the private repository
https://github.com/Shreyasswamy9/FruitstandAdsconsentpage.

## Verified production snapshot

`consent-site/` contains the source of the deployment currently assigned to
https://fruitstandconsent.vercel.app:

- Vercel project: `fruitstandconsent`.
- Production deployment: `dpl_2Pp5FxWkoFGzZDjifc5aPw7JKgKx`.
- Production was deployed on November 30, 2026.
- `/oauth/consent` is active and returns HTTP 200.
- **`/welcome` currently returns HTTP 404. There is no deployed welcome page.**
- The November 30 loopback redirect fix is included.

The repository does not silently add the prepared welcome application to the
production snapshot. Its full prepared source and email templates are preserved
under `docs/NOT_DEPLOYED/welcome-site/`. That version supports both routes but
is a different, undeployed application, so using it would change the production
bundle. Its original redirect function also predates the loopback fix; port the
same fix before considering that version for a future deployment.

## Layout

| Path | Contents |
| --- | --- |
| `consent-site/` | Exact current production source, package files, static source assets and Vercel configuration |
| `sql/` | Four saved baseline SQL scripts with date and ordering prefixes |
| `sql/NOT_DEPLOYED/` | Geography and demographics extension scripts, explicitly separated from the production baseline |
| `docs/NOT_DEPLOYED/welcome-site/` | Original prepared invitation/welcome application, including both route rewrites and email templates |
| `docs/source-reference/last-known-baseline/` | Last saved three-tool MCP/report importer baseline and reader-check source |
| `docs/source-reference/NOT_DEPLOYED-extensions/` | Latest saved MCP/importer source containing proposed geography/demographics additions |
| `docs/build-verification.json` | Production bundle hash, deployment identity, source comparison and build verification |
| `.env.example` | Variable names with empty values only |

The Edge Function reference files are included for completeness. They are saved
source copies, **not a fresh export of the live Supabase Edge Functions**. The
production consent-site source, by contrast, was verified against the current
Vercel deployment's source hashes. The MCP connection currently exposes only the
three original tools: import status, campaign performance and ad performance.

## Build the production consent site

Use Node.js 24 (the existing Vercel project uses `24.x`). From the repo root:

```sh
cd consent-site
npm ci
npm run build
```

`package-lock.json` pins the dependency graph. The direct dependencies are
`@supabase/supabase-js` 2.116.0 and `esbuild` 0.25.12. The existing build command
bundles and minifies `app.js` into `public/app.js`. The generated bundle is
ignored by Git and omitted from this source archive; reproduce it using the
commands above. `public/index.html` and `public/style.css` are source assets and
are included.

The production bundle was fetched directly and compared byte for byte with a
fresh build from this directory. See `build-verification.json` for the result.
An independent rebuild with the lockfile must reproduce the recorded SHA-256.

## Redirect behavior

The function retains its deployed name, `go(url)`. It requires HTTPS except for
HTTP redirects whose normalized hostname is exactly `localhost`, `127.0.0.1` or
`[::1]`. That permits Claude Code's loopback OAuth callback while rejecting
ordinary HTTP destinations and hostnames such as `localhost.example.com`.
Both approval/denial completion and already-resolved authorization requests use
this function. The exception changes no other consent logic.

The compiled production bundle contains `127.0.0.1` inside this redirect check;
minification renames the local `isLoopback` variable.

## Deploy the consent site from this repository

This handoff does not create another deployment or change Vercel settings.
For future deployments, use the existing `fruitstandconsent` project under the
Fruitstand team, rather than creating a second project.

For a Git-connected Vercel deployment:

1. Connect the intended private GitHub repository to the existing project.
2. Set **Root Directory** to `consent-site`.
3. Retain the existing Node.js 24 runtime.
4. Retain Build Command `npm run build` and Output Directory `public`.
5. Keep the existing custom domain/alias and project access settings.

For a CLI deployment, enter `consent-site/`, verify the existing project/team
link, and run `vercel --prod`. `.vercel/` is intentionally not committed.

`vercel.json` preserves the `/oauth/consent` rewrite, response headers,
content-security policy and no-store caching. It deliberately has no `/welcome`
rewrite because the current deployed configuration has none.

After deploying, verify:

```sh
curl --fail --silent https://fruitstandconsent.vercel.app/app.js | shasum -a 256
```

Compare with the recorded bundle SHA-256. Verify `/oauth/consent` loads and
complete an OAuth approval with a loopback client when testing that integration.
The build/hash check alone is not an end-to-end OAuth integration test.

## Credentials and public configuration

No actual passwords, service-role keys, Meta access tokens, sync trigger values
or database connection URLs belong in this repository. `.env.example` contains
empty variable assignments, not secrets. These variables document the broader
Edge Function configuration; the consent-site build does not consume that file.

The Supabase project URL and publishable key already embedded in consent-site
`app.js` are public client configuration and are preserved so the build remains
identical. The archived welcome version uses the same public client settings.
Its browser bundle is regenerated only when that version is intentionally built.

Configure sensitive values in the Supabase Edge Function secret store. The
scheduled importer also uses the separately configured Vault secret named
`fruitstand_sync_trigger`. The repository includes that secret's **name**, never
its value. The MCP database reader is separate from importer service-role access.

The login SQL retains the literal `REPLACE_WITH_YOUR_NEW_PASSWORD` placeholder.
It is not a real password. Supply the real value privately when applying SQL;
never commit a substituted script. No database URL is included anywhere.

## SQL dates and order

SQL filenames use the dates of the saved source packages plus sequence numbers.
The four baseline files are listed in their known setup order. The numbers for
the optional scripts describe the documented dependency/review sequence, **not
an independently reconstructed execution log**. SQL text is preserved except
for explicit NOT DEPLOYED comments added to optional scripts.

We do not have a complete database migration ledger or copies of every ad hoc
SQL statement ever entered into the dashboard. This archive contains every SQL
file recovered for the requested baseline and extension packages; it must not
be represented as a complete audited record of database execution.

See `SQL_STATUS.md` for all filenames and deployment boundaries. Do not apply all
scripts alphabetically to an existing database: the baseline includes CREATE
ROLE/TABLE statements and the optional geography migrations require pre-existing
user-created geography tables whose original CREATE TABLE/view definitions are
not available in these source files.

## Geography and demographics: NOT deployed

These packaged extension revisions are labelled NOT DEPLOYED as requested.
The historical geography record does show partial earlier installation/testing,
including Meta rejecting DMA and a proposed correction to `comscore_market`.
The complete corrected rollout and daily scheduling were never verified. The
demographic package explicitly says implemented and locally tested, not deployed
or backfilled. None of those extensions should be assumed active because the
source is present here.

Original extension READMEs remain in `docs/NOT_DEPLOYED/` for installation order,
limitations and provenance. Geography and demographic workers are independent
from the baseline ad/insights refresh. The existing `meta_geo_performance` view's
deployed definition was not recovered; it is not invented in this archive.

## Uploading the ZIP to GitHub

The ZIP's root contains `consent-site/`, `sql/`, `docs/`, `.gitignore` and
`.env.example`; there is no extra enclosing directory. Unzip and add those
entries at the repository root. The archive has no Git metadata, dependencies,
`.vercel` project links, environment values or generated build output.

GitHub's browser upload may not show hidden files in a desktop file picker;
ensure `.gitignore` and `.env.example` are included. Existing repository files
should be reviewed rather than overwritten blindly.
