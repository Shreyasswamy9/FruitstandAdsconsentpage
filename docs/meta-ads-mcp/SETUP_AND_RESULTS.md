# Meta Ads MCP — setup, verified capabilities, test results (2026-12-08)

Fruitstand uses **two connectors**:

| Connector | URL | Purpose | Writes? |
|---|---|---|---|
| Fruitstand Analysis (ours) | `https://jktpfzxxvaernnpxeyqt.supabase.co/functions/v1/fruitstand-analysis` | Custom reporting from our Supabase copy (daily, 1–2 days behind) | **Never** — read-only for every role |
| Meta Ads MCP (Meta's official) | `https://mcp.facebook.com/ads` | Live Meta reads + creating/managing campaigns, ad sets, ads, creatives | Yes — governed by Meta's rules (see §5) |

We are **not** building a custom write connector. Meta's official MCP covers the write actions we need.

Legend: ✅ tested here · 🟡 documented/derived but not yet tested by a real user · ❌ not available

---

## 1. Setup

### 1a. Claude Code (CLI / desktop Code tab) — ✅ tested
1. `claude mcp add --transport http --scope user meta-ads https://mcp.facebook.com/ads`
   - Meta's docs show `--client-id <META_APP_ID>`, but it is **not needed**: Meta's server supports dynamic client registration (`registration_endpoint: https://mcp.facebook.com/.well-known/register/ads`, PKCE, no client secret). Verified from the public metadata at `https://mcp.facebook.com/.well-known/oauth-protected-resource/ads` and `https://www.facebook.com/.well-known/oauth-authorization-server/ads`.
2. Start Claude Code interactively, run `/mcp` → **meta-ads** → **Authenticate** → Facebook Login for Business in the browser → approve.
3. `/mcp` should say *Signed in and connected to meta-ads*. `claude mcp list` shows `✔ Connected`.

Gotchas we hit:
- Sign-in must be done in an **interactive** session; `claude -p` cannot run OAuth.
- Claude Code auto-updated mid-setup; the first sign-in did not persist. Redoing `/mcp` in the updated version (`~/.local/bin/claude`) worked.
- A server added mid-conversation only loads in **new** sessions.

### 1b. claude.ai / Claude Team workspace — 🟡 not yet tested
Meta's docs give steps for Claude Code and ChatGPT only. Because Meta supports dynamic client registration (the same mechanism our own connector uses with claude.ai), a Team **Owner** should be able to add it as a custom connector:
1. claude.ai → Settings → Admin settings → Connectors → **Add custom connector**
2. Name `Meta Ads`, URL `https://mcp.facebook.com/ads`, Advanced settings empty → Add.
3. Each person then connects it themselves (Settings → Connectors → Meta Ads → Connect) with **their own** Facebook login.
Verify with a real Owner before rollout. Do **not** add it org-wide until §5 rules are set — every connected person acts with their own Meta permissions.

### 1c. Permissions & assets — ✅ verified for Shreyas's login
- Scopes requested by Meta: `ads_management ads_read catalog_management business_management pages_show_list pages_manage_ads facebook_branded_content_ads_brand instagram_basic instagram_branded_content_ads_brand ads_mcp_management` (minimum per docs: `ads_mcp_management` + `ads_read` or `ads_management`).
- A person also needs a role on the ad account, the Page and the Instagram account in Meta Business Settings; Meta's pages don't state the minimum role. Shreyas's login can read and create on all of them.
- Meta notes the feature is rolling out: account `1448975306585086` (also visible to Shreyas) reports MCP **disabled**; `33400844` reports **enabled**.

---

## 2. Verified account facts (read-only checks, ✅)

| Item | Value |
|---|---|
| Ad account | `act_33400844` — ACTIVE, payment method on file, `is_ads_mcp_enabled: true` |
| Currency | USD (budgets in cents; min daily budget $1.00) |
| Timezone | Not returned by Meta's MCP tools. Our importer records `America/New_York` from Meta's account data. |
| Owning business | `113218384450491` "Theodore Dresdner" (Ted's business portfolio) |
| Facebook Page | `109312118182610` Fruitstandny (lead-form terms not accepted → no lead ads) |
| Instagram | `17841446491000330` @fruitstandny (paired with the Page) |
| Purchase pixel | `951068325996992` "Correct PIxel 8.25.25" — browser + server events firing today; automatic advanced matching on; used by every active ad set (PURCHASE) |
| Stale pixels (don't use) | `198101349015263`, `2308238499372726`, `581171626557428` |
| Live structure | 1 active campaign `52618245045742` "Archival Sale Campaign November 26", 6 active ad sets at $50/day; 45 paused campaigns |
| Live link format | `https://www.fruitstandny.com/products/<handle>?utm_source=meta&utm_medium=paid_social&utm_campaign=<x>&utm_content=<y>` (UTMs in the link; `url_tags` empty) |
| Draft mode | **On** for this account: new campaigns/ad sets/ads are staged as drafts until published |

---

## 3. Verified capabilities (from the live tool list, ✅ — 119 tools)

Full inventory: `tool-inventory-2026-12-08.md`.

| Capability | Status | How |
|---|---|---|
| Image ads | ✅ tested | `ads_create_creative` with `image_hash` or `image_url` |
| Video ads | ✅ available, 🟡 untested | `ads_create_creative` with `video_id` (video must be `ready`; thumbnail optional) |
| Upload images/videos | ✅ available, 🟡 untested | `ads_creative_upload_media` (`upload_source` URL or LOCAL_FILE), or `ads_create_upload_url` → curl → `ads_finalize_upload` |
| Carousel, multi-media pool, catalog carousel, partnership ads, boost IG post | ✅ available, 🟡 untested | `ads_create_creative`, `ads_boost_ig_post` |
| Placement customization | ✅ available, 🟡 untested | creative `placement_customizations` (2–10 entries); ad-set placements via `targeting.publisher_platforms` + positions (omit for Advantage+ placements). Meta's overview calls video/placement multi-media "limited availability". |
| Previews | ✅ tested | `ads_get_ad_preview` (FB feed, IG feed/story/reels, Threads, …) |
| Campaign / ad set / ad creation | ✅ tested | `ads_create_campaign`, `ads_create_ad_set`, `ads_create_ad` — created as **DRAFT** (draft mode) or PAUSED |
| Budgets | ✅ tested (create) | ad-set `daily_budget`/`lifetime_budget` (ABO) or campaign budget (CBO); edits via `ads_update_entity` |
| Pause | ✅ tested | `ads_update_entity` `status: PAUSED` (also ARCHIVED, DELETED). **ACTIVE is not allowed here.** |
| Activation / publish | ✅ exists, ❌ not used | only `ads_activate_entity` ("starts spending budget"); activate top-down: campaign → ad sets → ads |
| Delete | exists | `ads_update_entity status: DELETED`; `ads_creative_delete` for unused creatives |
| Duplicate | exists | `ads_duplicate_entity` |
| AI image variations/edits | exists, 🟡 untested | `ads_creative_create_image_variations`, `ads_creative_update_image_elements` |
| Reporting, anomalies, benchmarks, activity log | exists | `ads_get_ad_entities`, `ads_insights_*`, `ads_account_get_activity_logs` |
| Live creative swap | ❌ | a live ad's creative can't be changed (draft ads can) |

Meta behaviours observed during the test:
- Ad set: Meta switched on **Advantage+ audience** by default and turned age max 65 into a suggestion (US + min age 18 kept as hard limits). Attribution defaulted to 7-day click + 1-day view.
- Campaign: Meta attached `promoted_object.product_catalog_id 1514902965543260` itself (unified sales campaign).
- Draft objects are stored with `status: ACTIVE` as their *publish* status unless set otherwise — publishing a default draft starts spending immediately. We set ours to PAUSED.

---

## 4. Draft workflow test (✅ 2026-12-08)

Record of objects so retries don't duplicate. **Before creating another test, search for campaigns containing "ZZ TEST".**

| Object | ID | Name | State |
|---|---|---|---|
| Campaign | `52627157625142` | ZZ TEST - Claude Meta MCP draft - DO NOT ACTIVATE - 2026-12-08 | Draft (never published), status PAUSED, validated, no errors |
| Ad set | `52627157636942` | ZZ TEST ad set - DO NOT ACTIVATE | Draft, PAUSED, $5.00/day, OFFSITE_CONVERSIONS, pixel `951068325996992` PURCHASE, US 18+ |
| Creative | `2087324368651554` | ZZ TEST creative - Flagship Tote (+ Meta suffix) | Standalone creative, not used by any live ad |
| Ad | `52627157665142` | ZZ TEST ad - DO NOT ACTIVATE | Draft, PAUSED, uses creative above |

Creative contents (no new claims): existing approved image `44ae50154d071397f7226f5d52af2cbe` (Flagship Tote, "Eight flags in the weave", 1080×1350, visually confirmed); primary text copied verbatim from the live ad's approved option (no price/discount); headline "Flagship Tote"; CTA SHOP_NOW; link `https://www.fruitstandny.com/products/flagship-tote?utm_source=meta&utm_medium=paid_social&utm_campaign=zz_test_claude_mcp&utm_content=draft_test`; Page 109312118182610; IG 17841446491000330.

Checks: retrieved all objects; previews rendered for Facebook mobile feed and Instagram feed (signed preview links, not stored); `ads_get_errors` on the account returned nothing for the new objects. Two unrelated pre-existing errors exist on old ads (`52522544675342`, `6895737451938`) — untouched.

Tool notes: `ads_get_errors` can't resolve draft IDs alone — pass the ad account ID.

Nothing was activated or published. No existing object was changed or deleted. The test drafts can be deleted from Ads Manager (Drafts) when no longer needed.

---

## 5. Controls: what actually enforces limits

| Control | Enforced by | Applies to direct Meta MCP users? |
|---|---|---|
| **Ads MCP server rules** (Business Suite → Settings → Integrations → Ads MCP server → ad account): block *Create campaigns*, block *Edit or set budget*, or block *Budgets set above $X* | **Meta's server** | ✅ Yes — every agent request on that ad account |
| New objects created as DRAFT/PAUSED | Meta's server (tool behaviour) | ✅ Yes |
| Activation only via `ads_activate_entity` | Meta's tool design | ✅ Yes |
| "Client asks for confirmation before activation" | **The AI client** (Claude's tool-permission prompt), not Meta | Only if the user hasn't auto-approved the tool |
| Claude Code `--allowedTools` / permission settings / deny rules | Claude Code on that machine | Only for that user's Claude Code |
| Our access roles (read/write/admin) | Our Fruitstand Analysis server | ❌ No — they govern our reporting connector only. **They cannot block anyone who connects directly to Meta's MCP.** |
| Prompt instructions ("never exceed $X") | Nothing — model guidance only | ❌ No |
| Meta account roles (who can advertise on 33400844, Page, IG) | Meta Business Settings | ✅ Yes — the real gate on who can act at all |

Recommendations:
1. **Set Ads MCP server rules now** (Ted, as full-control business admin): *Budgets set above this amount* → Blocked at a per-entity cap (e.g. $50/day); consider *Create campaigns* → Blocked for everyone except during supervised sessions. Verify the panel's exact options in Business Suite (we could not read them through the API).
2. **Limit Meta ad-account access** to the people who should act; give everyone else only our read-only Fruitstand Analysis connector.
3. **Keep `ads_activate_entity` behind a human**: in Claude Code, add it to a *deny* or *ask* permission rule; never auto-approve it.
4. **Overall spending allowance**: Meta's rules cap per-entity budgets, not a monthly total. Use an account **spending limit** in Meta Billing (Ads Manager → Payment settings → Account spending limit) as the hard ceiling, plus the per-budget MCP rule.
5. **Logging**: Meta's activity log (`ads_account_get_activity_logs`, Ads Manager history) records who changed what, including agent actions under the person's identity. For our own audit, copy daily activity logs into Supabase (future importer job).
6. **Emergency stop** (in order of speed): set the ad account spending limit to current spend; pause the campaign(s) in Ads Manager; set MCP rules *Create campaigns* + *Edit budget* to Blocked; remove the person's ad-account role or revoke the Meta app connection (Facebook settings → Business integrations).
7. **Fresh state before writes**: always read live Meta state (`ads_get_ad_entities`, `ads_get_errors`) before a write decision. Our Supabase reporting lags 1–2 days and must never be the basis for a budget change.

---

## 6. Conversation vs. background automation

| Works inside a Claude conversation (now) | Needs a scheduled background service (not built) |
|---|---|
| Upload creative, build campaign/ad set/ad as drafts, preview, adjust, pause | Unattended daily budget reallocation, auto-pausing poor performers, launching on a schedule |
| Human reviews preview and explicitly approves activation | A service with its own credential, hard limits in code, kill switch and logging |

Meta's tools carry a `scheduled_task_run` flag, so scheduled agent runs are anticipated, but **no unattended spending was set up here**. Any background job must (a) use a dedicated identity with minimal ad-account role, (b) read fresh Meta state, (c) stay within Meta-enforced MCP rules + account spending limit, (d) log every action, (e) have a tested emergency stop.

---

## 7. What remains before live spending
1. Ted sets Ads MCP server rules + an account spending limit (owner-only).
2. Decide who gets Meta ad-account access and the Meta Ads connector.
3. Test the claude.ai custom-connector path with a real Owner/teammate.
4. Test video upload + video creative and placement customization with an approved video.
5. Agree an operating policy (who may activate, max budget per ad set, total monthly allowance, review cadence).
6. Supervised first launch: a human approves `ads_activate_entity` in a conversation, then monitors.
7. Only after that: consider a background service with code-enforced limits.
