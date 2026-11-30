type Json = null | boolean | number | string | Json[] | { [key: string]: Json };
type Row = Record<string, unknown>;

const JSON_HEADERS = { "content-type": "application/json; charset=utf-8" };
const ACCOUNT_ID = Deno.env.get("META_AD_ACCOUNT_ID") ?? "33400844";
const API_VERSION = Deno.env.get("META_API_VERSION") ?? "v25.0";
const GRAPH_ROOT = `https://graph.facebook.com/${API_VERSION}`;

class HttpError extends Error {
  constructor(public status: number, message: string, public details?: unknown) {
    super(message);
  }
}

function env(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new HttpError(503, `Missing server secret: ${name}`);
  return value;
}

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), { status, headers: JSON_HEADERS });
}

function tokenFrom(req: Request): string {
  return (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
}

function requireTriggerSecret(req: Request): void {
  const expected = env("SYNC_TRIGGER_SECRET");
  const actual = tokenFrom(req);
  if (!actual || actual.length !== expected.length) throw new HttpError(401, "Unauthorized");
  let mismatch = 0;
  for (let i = 0; i < actual.length; i++) mismatch |= actual.charCodeAt(i) ^ expected.charCodeAt(i);
  if (mismatch !== 0) throw new HttpError(401, "Unauthorized");
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function cleanMetaUrl(input: string): string {
  const url = new URL(input);
  if (url.origin !== "https://graph.facebook.com" || url.username || url.password) throw new HttpError(502, "Rejected unexpected Meta URL");
  url.searchParams.delete("access_token");
  return url.toString();
}

function safeMetaPayload(payload: Row): Row {
  const output: Row = { ...payload };
  const paging = payload.paging as Row | undefined;
  if (paging) {
    const cursors = paging.cursors as Row | undefined;
    output.paging = {
      cursors: cursors ? { before: cursors.before ?? null, after: cursors.after ?? null } : null,
      has_next: typeof paging.next === "string",
      has_previous: typeof paging.previous === "string",
    };
  }
  return output;
}

async function sha256(value: string): Promise<string> {
  const bytes = new TextEncoder().encode(value);
  const hash = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(hash)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

function canonical(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(canonical).join(",")}]`;
  if (value && typeof value === "object") {
    const object = value as Row;
    return `{${Object.keys(object).sort().map((key) => `${JSON.stringify(key)}:${canonical(object[key])}`).join(",")}}`;
  }
  return JSON.stringify(value);
}

async function metaFetch(url: string, attempts = 4): Promise<Row> {
  const accessToken = env("META_ACCESS_TOKEN");
  let lastError: unknown;
  for (let attempt = 0; attempt < attempts; attempt++) {
    try {
      const response = await fetch(cleanMetaUrl(url), {
        method: "GET",
        redirect: "error",
        signal: AbortSignal.timeout(15000),
        headers: { authorization: `Bearer ${accessToken}` },
      });
      const payload = await response.json() as Row;
      if (response.ok) return payload;
      const retryable = response.status === 429 || response.status >= 500;
      if (!retryable || attempt === attempts - 1) {
        const detail = (payload.error ?? {}) as Row;
        const message = redact(String(detail.message ?? "No error message"));
        throw new HttpError(502, `Meta API returned ${response.status}: ${message}`, {
          endpoint: new URL(url).pathname,
          code: typeof detail.code === "number" ? detail.code : null,
          subcode: typeof detail.error_subcode === "number" ? detail.error_subcode : null,
        });
      }
      const retryAfter = Number(response.headers.get("retry-after") ?? 0);
      await sleep(Math.min(10_000, retryAfter > 0 ? retryAfter * 1000 : 500 * 2 ** attempt));
    } catch (error) {
      if (error instanceof HttpError) throw error;
      lastError = error;
      if (attempt === attempts - 1) break;
      await sleep(500 * 2 ** attempt);
    }
  }
  throw new HttpError(502, "Meta API request failed", String(lastError));
}

async function db(
  path: string,
  options: { method?: string; body?: unknown; prefer?: string } = {},
): Promise<unknown> {
  const base = env("SUPABASE_URL");
  const key = env("SUPABASE_SERVICE_ROLE_KEY");
  const response = await fetch(`${base}/rest/v1/${path}`, {
    method: options.method ?? "GET",
    headers: {
      ...JSON_HEADERS,
      apikey: key,
      authorization: `Bearer ${key}`,
      ...(options.prefer ? { prefer: options.prefer } : {}),
    },
    body: options.body === undefined ? undefined : JSON.stringify(options.body),
  });
  const text = await response.text();
  const result = text ? JSON.parse(text) : null;
  if (!response.ok) throw new HttpError(500, `Database request failed: ${response.status}`, result);
  return result;
}

async function insertReturning(table: string, body: Row): Promise<Row> {
  const rows = await db(table, { method: "POST", body, prefer: "return=representation" }) as Row[];
  if (!rows?.[0]) throw new HttpError(500, `No row returned from ${table}`);
  return rows[0];
}

async function upsert(table: string, rows: Row[], conflict: string): Promise<number> {
  if (rows.length === 0) return 0;
  await db(`${table}?on_conflict=${encodeURIComponent(conflict)}`, {
    method: "POST",
    body: rows,
    prefer: "resolution=merge-duplicates,return=minimal",
  });
  return rows.length;
}

async function patch(table: string, query: string, values: Row): Promise<void> {
  await db(`${table}?${query}`, { method: "PATCH", body: values, prefer: "return=minimal" });
}

interface PageContext {
  syncRunId: string;
  endpoint: string;
  rowsReceived: number;
  pagesReceived: number;
}

async function fetchAll(initialUrl: string, context: PageContext, endpoint: string): Promise<Row[]> {
  const rows: Row[] = [];
  let next: string | null = initialUrl;
  let page = 0;
  while (next) {
    page += 1;
    const payload = await metaFetch(next);
    const data = Array.isArray(payload.data) ? payload.data as Row[] : [];
    const safe = safeMetaPayload(payload);
    await insertReturning("meta_raw_api_pages", {
      sync_run_id: context.syncRunId,
      endpoint,
      request_params: page === 1 ? Object.fromEntries(new URL(initialUrl).searchParams) : {},
      response_payload: safe,
      response_headers: {},
      page_number: page,
      payload_sha256: await sha256(canonical(safe)),
    });
    rows.push(...data);
    context.rowsReceived += data.length;
    context.pagesReceived += 1;
    const candidate = (payload.paging as Row | undefined)?.next;
    next = typeof candidate === "string" ? cleanMetaUrl(candidate) : null;
    if (page >= 500) throw new HttpError(502, "Meta pagination exceeded safety limit");
  }
  return rows;
}

function url(path: string, fields: string[], extra: Record<string, string> = {}): string {
  const result = new URL(`${GRAPH_ROOT}/${path}`);
  result.searchParams.set("fields", fields.join(","));
  result.searchParams.set("limit", "200");
  for (const [key, value] of Object.entries(extra)) result.searchParams.set(key, value);
  return result.toString();
}

function asNumber(value: unknown): number | null {
  if (value === null || value === undefined || value === "") return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : null;
}

function asInteger(value: unknown): number | null {
  const parsed = asNumber(value);
  return parsed === null ? null : Math.trunc(parsed);
}

function moneyFromMinorUnits(value: unknown): number | null {
  const parsed = asNumber(value);
  return parsed === null ? null : parsed / 100;
}

function actionValue(source: unknown, preferred: string[]): number | null {
  if (!Array.isArray(source)) return null;
  const map = new Map<string, number>();
  for (const item of source) {
    if (!item || typeof item !== "object") continue;
    const row = item as Row;
    const value = asNumber(row.value);
    if (typeof row.action_type === "string" && value !== null) map.set(row.action_type, value);
  }
  for (const key of preferred) if (map.has(key)) return map.get(key)!;
  return null;
}

function normalizeCampaign(row: Row): Row {
  return {
    campaign_id: row.id,
    ad_account_id: ACCOUNT_ID,
    name: row.name,
    objective: row.objective ?? null,
    status: row.status ?? null,
    effective_status: row.effective_status ?? null,
    buying_type: row.buying_type ?? null,
    special_ad_categories: row.special_ad_categories ?? [],
    daily_budget: moneyFromMinorUnits(row.daily_budget),
    lifetime_budget: moneyFromMinorUnits(row.lifetime_budget),
    start_time: row.start_time ?? null,
    stop_time: row.stop_time ?? null,
    meta_created_time: row.created_time ?? null,
    meta_updated_time: row.updated_time ?? null,
    last_seen_at: new Date().toISOString(),
    raw_payload: row,
  };
}

function normalizeAdSet(row: Row): Row {
  return {
    ad_set_id: row.id,
    campaign_id: row.campaign_id,
    ad_account_id: ACCOUNT_ID,
    name: row.name,
    status: row.status ?? null,
    effective_status: row.effective_status ?? null,
    optimization_goal: row.optimization_goal ?? null,
    billing_event: row.billing_event ?? null,
    bid_strategy: row.bid_strategy ?? null,
    daily_budget: moneyFromMinorUnits(row.daily_budget),
    lifetime_budget: moneyFromMinorUnits(row.lifetime_budget),
    budget_remaining: moneyFromMinorUnits(row.budget_remaining),
    promoted_object: row.promoted_object ?? {},
    targeting: row.targeting ?? {},
    attribution_spec: row.attribution_spec ?? [],
    start_time: row.start_time ?? null,
    end_time: row.end_time ?? null,
    meta_created_time: row.created_time ?? null,
    meta_updated_time: row.updated_time ?? null,
    last_seen_at: new Date().toISOString(),
    raw_payload: row,
  };
}

function normalizeCreative(row: Row): Row {
  const linkData = ((row.object_story_spec as Row | undefined)?.link_data ?? {}) as Row;
  const videoData = ((row.object_story_spec as Row | undefined)?.video_data ?? {}) as Row;
  // v15: optional Instagram post details, attached by structure_refresh for ads that use an existing post.
  const ig = (row._instagram_media ?? {}) as Row;
  return {
    creative_id: row.id,
    ad_account_id: ACCOUNT_ID,
    name: row.name ?? null,
    title: row.title ?? linkData.name ?? videoData.title ?? null,
    body: row.body ?? linkData.message ?? videoData.message ?? ig.caption ?? null,
    call_to_action_type: ((linkData.call_to_action as Row | undefined)?.type ??
      (videoData.call_to_action as Row | undefined)?.type ?? row.call_to_action_type ?? null),
    link_url: row.link_url ?? linkData.link ?? null,
    image_url: row.image_url ?? (ig.media_type !== "VIDEO" ? ig.media_url : null) ?? null,
    thumbnail_url: row.thumbnail_url ?? ig.thumbnail_url ?? null,
    video_id: row.video_id ?? videoData.video_id ?? null,
    instagram_permalink_url: row.instagram_permalink_url ?? ig.permalink ?? null,
    object_story_id: row.object_story_id ?? null,
    object_story_spec: row.object_story_spec ?? {},
    asset_feed_spec: row.asset_feed_spec ?? {},
    degrees_of_freedom_spec: row.degrees_of_freedom_spec ?? {},
    url_tags: row.url_tags ?? null,
    meta_created_time: row.created_time ?? null,
    meta_updated_time: row.updated_time ?? null,
    last_seen_at: new Date().toISOString(),
    raw_payload: row,
  };
}

function normalizeAd(row: Row): Row {
  const creative = (row.creative ?? {}) as Row;
  return {
    ad_id: row.id,
    ad_set_id: row.adset_id,
    campaign_id: row.campaign_id,
    creative_id: creative.id ?? null,
    ad_account_id: ACCOUNT_ID,
    name: row.name,
    status: row.status ?? null,
    effective_status: row.effective_status ?? null,
    bid_amount: moneyFromMinorUnits(row.bid_amount),
    meta_created_time: row.created_time ?? null,
    meta_updated_time: row.updated_time ?? null,
    last_seen_at: new Date().toISOString(),
    raw_payload: row,
  };
}

async function normalizeInsight(row: Row, syncRunId: string): Promise<Row> {
  const breakdowns: Row = {};
  const attribution = String(row.attribution_setting ?? "");
  const keyParts = [
    ACCOUNT_ID, "ad", row.date_start, row.date_stop, row.campaign_id,
    row.adset_id, row.ad_id, attribution, canonical(breakdowns),
  ].map((value) => String(value ?? ""));
  return {
    natural_key: await sha256(keyParts.join("|")),
    ad_account_id: ACCOUNT_ID,
    level: "ad",
    date_start: row.date_start,
    date_stop: row.date_stop,
    campaign_id: row.campaign_id,
    ad_set_id: row.adset_id,
    ad_id: row.ad_id,
    campaign_name: row.campaign_name ?? null,
    ad_set_name: row.adset_name ?? null,
    ad_name: row.ad_name ?? null,
    objective: row.objective ?? null,
    optimization_goal: row.optimization_goal ?? null,
    attribution_setting: attribution,
    breakdowns,
    currency: row.account_currency ?? null,
    impressions: asInteger(row.impressions) ?? 0,
    reach: asInteger(row.reach) ?? 0,
    frequency: asNumber(row.frequency),
    spend: asNumber(row.spend) ?? 0,
    clicks: asInteger(row.clicks) ?? 0,
    unique_clicks: asInteger(row.unique_clicks),
    inline_link_clicks: asInteger(row.inline_link_clicks),
    outbound_clicks: actionValue(row.outbound_clicks, ["outbound_click"]),
    landing_page_views: actionValue(row.actions, ["landing_page_view"]),
    content_views: actionValue(row.actions, ["omni_view_content", "view_content", "offsite_conversion.fb_pixel_view_content"]),
    adds_to_cart: actionValue(row.actions, ["omni_add_to_cart", "add_to_cart", "offsite_conversion.fb_pixel_add_to_cart"]),
    checkouts_initiated: actionValue(row.actions, ["omni_initiated_checkout", "initiate_checkout", "offsite_conversion.fb_pixel_initiate_checkout"]),
    purchases: actionValue(row.actions, ["omni_purchase", "purchase", "offsite_conversion.fb_pixel_purchase"]),
    purchase_value: actionValue(row.action_values, ["omni_purchase", "purchase", "offsite_conversion.fb_pixel_purchase"]),
    leads: actionValue(row.actions, ["omni_lead", "lead", "offsite_conversion.fb_pixel_lead"]),
    ctr: asNumber(row.ctr),
    cpc: asNumber(row.cpc),
    cpm: asNumber(row.cpm),
    cpp: asNumber(row.cpp),
    cost_per_inline_link_click: asNumber(row.cost_per_inline_link_click),
    cost_per_landing_page_view: actionValue(row.cost_per_action_type, ["landing_page_view"]),
    actions: row.actions ?? [],
    action_values: row.action_values ?? [],
    cost_per_action_type: row.cost_per_action_type ?? [],
    conversions: row.conversions ?? [],
    conversion_values: row.conversion_values ?? [],
    raw_payload: row,
    source_sync_run_id: syncRunId,
    fetched_at: new Date().toISOString(),
  };
}

async function syncObjects(context: PageContext): Promise<number> {
  const root = `act_${ACCOUNT_ID}`;
  const campaigns = await fetchAll(url(`${root}/campaigns`, [
    "id", "name", "objective", "status", "effective_status", "buying_type",
    "special_ad_categories", "daily_budget", "lifetime_budget", "start_time",
    "stop_time", "created_time", "updated_time",
  ]), context, "campaigns");
  let upserted = await upsert("meta_campaigns", campaigns.map(normalizeCampaign), "campaign_id");

  const adSets = await fetchAll(url(`${root}/adsets`, [
    "id", "campaign_id", "name", "status", "effective_status", "optimization_goal",
    "billing_event", "bid_strategy", "daily_budget", "lifetime_budget", "budget_remaining",
    "promoted_object", "targeting", "attribution_spec", "start_time", "end_time",
    "created_time", "updated_time",
  ]), context, "adsets");
  upserted += await upsert("meta_ad_sets", adSets.map(normalizeAdSet), "ad_set_id");

  const creatives = await fetchAll(url(`${root}/adcreatives`, [
    "id", "name", "title", "body", "link_url", "image_url", "thumbnail_url",
    "video_id", "instagram_permalink_url", "object_story_id", "object_story_spec",
    "asset_feed_spec", "degrees_of_freedom_spec", "url_tags",
  ], { limit: "5" }), context, "adcreatives");
  upserted += await upsert("meta_creatives", creatives.map(normalizeCreative), "creative_id");

  const ads = await fetchAll(url(`${root}/ads`, [
    "id", "adset_id", "campaign_id", "creative{id}", "name", "status",
    "effective_status", "bid_amount", "created_time", "updated_time",
  ]), context, "ads");
  upserted += await upsert("meta_ads", ads.map(normalizeAd), "ad_id");
  return upserted;
}

function isoDate(value: Date): string {
  return value.toISOString().slice(0, 10);
}

function dateDaysAgo(days: number): string {
  const date = new Date();
  date.setUTCDate(date.getUTCDate() - days);
  return isoDate(date);
}

async function syncInsights(context: PageContext, since: string, until: string): Promise<number> {
  const fields = [
    "account_id", "account_name", "account_currency", "campaign_id", "campaign_name",
    "adset_id", "adset_name", "ad_id", "ad_name", "date_start", "date_stop",
    "objective", "optimization_goal", "attribution_setting", "impressions", "reach",
    "frequency", "spend", "clicks", "unique_clicks", "inline_link_clicks",
    "outbound_clicks", "ctr", "cpc", "cpm", "cpp", "cost_per_inline_link_click",
    "actions", "action_values", "cost_per_action_type", "conversions", "conversion_values",
  ];
  const rows = await fetchAll(url(`act_${ACCOUNT_ID}/insights`, fields, {
    level: "ad",
    time_increment: "1",
    time_range: JSON.stringify({ since, until }),
    action_attribution_windows: JSON.stringify(["7d_click", "1d_view"]),
    action_report_time: "conversion",
    use_unified_attribution_setting: "true",
  }), context, "insights");
  const normalized = await Promise.all(rows.map((row) => normalizeInsight(row, context.syncRunId)));
  return upsert("meta_insights_daily", normalized, "natural_key");
}

async function connection(): Promise<Row> {
  const rows = await db(
    `meta_connections?ad_account_id=eq.${ACCOUNT_ID}&is_active=eq.true&select=id,ad_account_id,business_portfolio_id`,
  ) as Row[];
  if (!rows?.[0]) throw new HttpError(500, `No active connection for ad account ${ACCOUNT_ID}`);
  return rows[0];
}


function redact(value: string): string {
  let result = value;
  for (const name of ["META_ACCESS_TOKEN", "SYNC_TRIGGER_SECRET", "SUPABASE_SERVICE_ROLE_KEY"]) {
    const secret = Deno.env.get(name);
    if (secret) result = result.split(secret).join("[REDACTED]");
  }
  return result.replace(/https?:\/\/[^\s]+/g, "[URL REDACTED]").slice(0, 1200);
}

async function diagnoseCreatives(): Promise<Row> {
  const groups = [
    ["id", "name"],
    ["id", "name", "title", "body", "link_url"],
    ["id", "image_url", "thumbnail_url", "video_id"],
    ["id", "instagram_permalink_url", "object_story_id"],
    ["id", "object_story_spec"],
    ["id", "asset_feed_spec"],
    ["id", "degrees_of_freedom_spec", "url_tags"],
  ];
  const results: Row[] = [];
  for (const fields of groups) {
    try {
      const payload = await metaFetch(url(`act_${ACCOUNT_ID}/adcreatives`, fields, {limit:"5"}), 1);
      if (!Array.isArray(payload.data)) throw new HttpError(502, "Unexpected response shape");
      results.push({fields, ok:true, rows:payload.data.length});
    } catch (error) {
      results.push({fields, ok:false, error:redact(error instanceof Error ? error.message : "Request failed"),
        details:error instanceof HttpError ? error.details : null});
    }
  }
  return {mode:"diagnose_creatives", ok:results.every(r=>r.ok), results};
}


async function creativeBatch(): Promise<Row> {
  const link = await connection();
  const resource = "creative_batch_v1";
  const saved = await db(`meta_sync_state?connection_id=eq.${link.id}&resource_name=eq.${resource}`) as Row[];
  let state = (saved[0]?.state ?? {}) as Row;
  if (state.done === true) return {ok:true, mode:"creatives_batch", done:true, pages_total:state.pages, rows_total:state.rows};
  let runId = state.run_id as string | undefined;
  if (!runId) {
    const run = await insertReturning("meta_sync_runs", {
      connection_id:link.id, sync_type:"objects", status:"running", api_version:API_VERSION,
      metadata:{mode:"creatives_batch"}
    });
    runId = String(run.id);
    state = {run_id:runId, pages:0, rows:0, after:null, done:false};
    await upsert("meta_sync_state", [{connection_id:link.id,resource_name:resource,state}], "connection_id,resource_name");
  }
  const fields = ["id","name","title","body","link_url","image_url","thumbnail_url",
    "video_id","instagram_permalink_url","object_story_id","object_story_spec",
    "asset_feed_spec","degrees_of_freedom_spec","url_tags"];
  const started = Date.now();
  let processed = 0;
  while (processed < 5 && Date.now() - started < 35000) {
    const params: Record<string,string> = {limit:"5"};
    if (state.after) params.after = String(state.after);
    const requestUrl = url(`act_${ACCOUNT_ID}/adcreatives`,fields,params);
    const payload = await metaFetch(requestUrl,1);
    if (!Array.isArray(payload.data)) throw new HttpError(502,"Unexpected creative response");
    const rows = payload.data as Row[];
    const paging = payload.paging as Row | undefined;
    const after = (paging?.cursors as Row | undefined)?.after;
    const hasNext = typeof paging?.next === "string";
    if (hasNext && (typeof after !== "string" || after === state.after)) {
      throw new HttpError(502,"Invalid or repeated creative cursor");
    }
    const page = Number(state.pages) + 1;
    const safe = safeMetaPayload(payload);
    // Upserts make replay safe if a request stops before checkpointing.
    await upsert("meta_raw_api_pages", [{
      sync_run_id:runId,endpoint:"adcreatives",page_number:page,
      request_params:params,response_payload:safe,response_headers:{},
      payload_sha256:await sha256(canonical(safe))
    }],"sync_run_id,endpoint,page_number");
    await upsert("meta_creatives",rows.map(normalizeCreative),"creative_id");
    state = {run_id:runId,pages:page,rows:Number(state.rows)+rows.length,
      after:hasNext ? after : null,done:!hasNext};
    await upsert("meta_sync_state",[{connection_id:link.id,resource_name:resource,state}],
      "connection_id,resource_name");
    await patch("meta_sync_runs",`id=eq.${runId}`,{
      status:state.done ? "succeeded" : "partial",
      pages_received:state.pages,rows_received:state.rows,rows_upserted:state.rows,
      completed_at:state.done ? new Date().toISOString() : null
    });
    processed++;
    if (state.done) break;
  }
  return {ok:true,mode:"creatives_batch",done:state.done,pages_this_request:processed,
    pages_total:state.pages,rows_total:state.rows};
}


const ADS_FIELDS = ["id","adset_id","campaign_id","creative{id}","name","status","effective_status","bid_amount","created_time","updated_time"];
// Full object fields (v15). Used for new parents and for the daily structure_refresh.
const CAMPAIGN_FIELDS = ["id","name","objective","status","effective_status","buying_type","special_ad_categories","daily_budget","lifetime_budget","start_time","stop_time","created_time","updated_time"];
const ADSET_FIELDS = ["id","campaign_id","name","status","effective_status","optimization_goal","billing_event","bid_strategy","daily_budget","lifetime_budget","budget_remaining","promoted_object","targeting","attribution_spec","start_time","end_time","created_time","updated_time"];
// Base set is the one creative_batch_v1 used successfully; the extra fields are tried first and dropped on error.
const CREATIVE_BASE_FIELDS = ["id","name","title","body","link_url","image_url","thumbnail_url","video_id","instagram_permalink_url","object_story_id","object_story_spec","asset_feed_spec","degrees_of_freedom_spec","url_tags"];
const CREATIVE_FIELDS = [...CREATIVE_BASE_FIELDS,"call_to_action_type","effective_object_story_id","effective_instagram_media_id"];
const INSTAGRAM_MEDIA_FIELDS = ["caption","permalink","media_type","media_url","thumbnail_url"];
const INSIGHT_FIELDS = ["account_id","account_currency","campaign_id","campaign_name","adset_id","adset_name","ad_id","ad_name","date_start","date_stop","attribution_setting","impressions","reach","frequency","spend","clicks","unique_clicks","inline_link_clicks","outbound_clicks","ctr","cpc","cpm","cpp","actions","action_values","cost_per_action_type"];
function shiftDay(day: string, offset: number): string {
  const date = new Date(day + "T12:00:00Z");
  date.setUTCDate(date.getUTCDate()+offset);
  return isoDate(date);
}
async function ensureAdParents(row: Row): Promise<void> {
  for (const [table,key,id,fields,normalize] of [
    ["meta_campaigns","campaign_id",row.campaign_id,CAMPAIGN_FIELDS,normalizeCampaign],
    ["meta_ad_sets","ad_set_id",row.adset_id,ADSET_FIELDS,normalizeAdSet],
    ["meta_creatives","creative_id",(row.creative as Row | undefined)?.id,CREATIVE_BASE_FIELDS,normalizeCreative],
  ] as [string,string,unknown,string[],(r:Row)=>Row][]) {
    if (!id) continue;
    const existing = await db(table+"?"+key+"=eq."+id+"&select="+key) as Row[];
    if (!existing.length) await upsert(table,[normalize(await metaFetch(url(String(id),fields),1))],key);
  }
}
async function dataBatch(kind: "ads" | "insights"): Promise<Row> {
  const link = await connection();
  const resource = kind+"_batch_v1";
  const saved = await db("meta_sync_state?connection_id=eq."+link.id+"&resource_name=eq."+resource) as Row[];
  let state = (saved[0]?.state ?? {}) as Row;
  if (state.done) return {ok:true,mode:kind+"_batch",...state};
  if (!state.run_id) {
    const account = await metaFetch(url("act_"+ACCOUNT_ID,["id","timezone_name","currency"]),1);
    if (!account.timezone_name) throw new HttpError(502,"Account timezone missing");
    const today = new Intl.DateTimeFormat("en-CA",{timeZone:String(account.timezone_name),year:"numeric",month:"2-digit",day:"2-digit"}).format(new Date());
    const since=shiftDay(today,-30), until=shiftDay(today,-1);
    const run=await insertReturning("meta_sync_runs",{connection_id:link.id,sync_type:kind==="ads"?"objects":"insights",status:"running",api_version:API_VERSION,
      requested_since:kind==="insights"?since:null,requested_until:kind==="insights"?until:null,
      metadata:{mode:kind+"_batch",timezone:account.timezone_name,action_report_time:"impression",use_unified_attribution_setting:true}});
    state={run_id:run.id,pages:0,rows:0,after:null,done:false,since,until,day:since};
    await upsert("meta_sync_state",[{connection_id:link.id,resource_name:resource,state}],"connection_id,resource_name");
  }
  try {
    const params:Record<string,string>={limit:kind==="ads"?"5":"25"};
    if(state.after) params.after=String(state.after);
    if(kind==="insights") Object.assign(params,{level:"ad",time_increment:"1",time_range:JSON.stringify({since:state.day,until:state.day}),action_report_time:"impression",use_unified_attribution_setting:"true"});
    const payload=await metaFetch(url("act_"+ACCOUNT_ID+"/"+kind,kind==="ads"?ADS_FIELDS:INSIGHT_FIELDS,params),1);
    if(!Array.isArray(payload.data)) throw new HttpError(502,"Invalid "+kind+" response");
    const rows=payload.data as Row[];
    const paging=payload.paging as Row|undefined;
    const hasNext=typeof paging?.next==="string";
    const after=(paging?.cursors as Row|undefined)?.after;
    if(hasNext && (typeof after!=="string" || after===state.after)) throw new HttpError(502,"Invalid pagination cursor");
    if(kind==="ads") {
      for(const row of rows) await ensureAdParents(row);
      await upsert("meta_ads",rows.map(normalizeAd),"ad_id");
    } else {
      if(rows.some(r=>r.date_start!==state.day || r.date_stop!==state.day || String(r.account_id)!==ACCOUNT_ID)) throw new HttpError(502,"Unexpected insight date or account");
      await upsert("meta_insights_daily",await Promise.all(rows.map(r=>normalizeInsight(r,String(state.run_id)))),"natural_key");
    }
    const page=Number(state.pages)+1, safe=safeMetaPayload(payload);
    await upsert("meta_raw_api_pages",[{sync_run_id:state.run_id,endpoint:kind,page_number:page,request_params:params,response_payload:safe,response_headers:{},payload_sha256:await sha256(canonical(safe))}],"sync_run_id,endpoint,page_number");
    state={...state,pages:page,rows:Number(state.rows)+rows.length,after:hasNext?after:null,done:!hasNext && (kind==="ads" || state.day===state.until),error:null};
    if(!hasNext && kind==="insights" && !state.done) state.day=shiftDay(String(state.day),1);
    await upsert("meta_sync_state",[{connection_id:link.id,resource_name:resource,state}],"connection_id,resource_name");
    await patch("meta_sync_runs","id=eq."+state.run_id,{status:state.done?"succeeded":"partial",pages_received:state.pages,rows_received:state.rows,rows_upserted:state.rows,completed_at:state.done?new Date().toISOString():null,error_message:null});
    return {ok:true,mode:kind+"_batch",done:state.done,pages_total:state.pages,rows_total:state.rows,day:state.day,since:state.since,until:state.until};
  } catch(error) {
    await patch("meta_sync_runs","id=eq."+state.run_id,{status:"partial",error_message:redact(error instanceof Error?error.message:"Batch failed")});
    throw error;
  }
}


// Geography uses ad-level rows so different ad-set attribution settings are never
// collapsed by a campaign-level Meta request. SQL aggregates only compatible rows.
const GEO_FIELDS = [...INSIGHT_FIELDS.filter(f => !["frequency","unique_clicks","outbound_clicks","ctr","cpc","cpm","cpp","cost_per_action_type"].includes(f)), "purchase_roas"];
async function geoBatch(kind: "region" | "comscore_market"): Promise<Row> {
  const claim = await db("rpc/fruitstand_geo_claim", {method:"POST",body:{p_kind:kind}}) as Row | null;
  if (!claim) return {ok:true,mode:`geo_${kind}_batch`,idle:true};
  const state = claim.state as Row;
  const lease = String(claim.lease);
  try {
    const params: Record<string,string> = {level:"ad",limit:"25",breakdowns:kind,time_increment:"1",
      time_range:JSON.stringify({since:state.day,until:state.day}),
      action_report_time:"impression",use_unified_attribution_setting:"true"};
    if(state.after) params.after=String(state.after);
    const payload=await metaFetch(url(`act_${ACCOUNT_ID}/insights`,GEO_FIELDS,params),3);
    if(!Array.isArray(payload.data)) throw new HttpError(502,"Invalid geographic response");
    const rows=payload.data as Row[];
    const paging=payload.paging as Row|undefined;
    const hasNext=typeof paging?.next==="string";
    const after=(paging?.cursors as Row|undefined)?.after;
    if(hasNext && (typeof after!=="string" || after===state.after)) throw new HttpError(502,"Invalid geographic cursor");
    const normalized=rows.map(r=>{
      if(r.date_start!==state.day || r.date_stop!==state.day || String(r.account_id)!==ACCOUNT_ID || !r.ad_id || !r.campaign_id || !r.account_currency || !r.attribution_setting || r[kind]===undefined || r[kind]===null)
        throw new HttpError(502,"Geographic row missing identity, attribution, currency, geography or expected date; no checkpoint advanced");
      return {...r,reported_purchases:actionValue(r.actions,["omni_purchase","purchase","offsite_conversion.fb_pixel_purchase"]),
        attributed_purchase_value:actionValue(r.action_values,["omni_purchase","purchase","offsite_conversion.fb_pixel_purchase"])};
    });
    return await db("rpc/fruitstand_geo_commit", {method:"POST",body:{p_kind:kind,p_lease:lease,p_rows:normalized,p_after:hasNext?after:null}}) as Row;
  } catch(error) {
    await db("rpc/fruitstand_geo_error",{method:"POST",body:{p_kind:kind,p_lease:lease,p_error:redact(error instanceof Error?error.message:"Geographic import failed")}});
    throw error;
  }
}

// v15: refresh campaign/ad set setup (status, budgets, targeting, bid strategy) and the creatives of
// recently delivering ads (copy, CTA, links, images, Instagram caption). Read-only toward Meta (GET only).
async function structureRefresh(): Promise<Row> {
  const link = await connection();
  const started = Date.now();
  const syncRun = await insertReturning("meta_sync_runs", {
    connection_id: link.id, sync_type: "objects", status: "running", api_version: API_VERSION,
    metadata: { mode: "structure_refresh" },
  });
  const context: PageContext = { syncRunId: String(syncRun.id), endpoint: "", rowsReceived: 0, pagesReceived: 0 };
  const root = `act_${ACCOUNT_ID}`;
  const result: Row = { campaigns: 0, ad_sets: 0, ad_sets_skipped_missing_campaign: 0, creatives: 0,
    creatives_reduced_fields: 0, instagram_captions: 0, creative_errors: 0, creatives_skipped_time: 0 };
  try {
    const campaigns = await fetchAll(url(`${root}/campaigns`, CAMPAIGN_FIELDS, { limit: "100" }), context, "campaigns");
    result.campaigns = await upsert("meta_campaigns", campaigns.map(normalizeCampaign), "campaign_id");

    // Ad sets reference campaigns by foreign key; skip any whose campaign Meta did not return and we never stored.
    const adSets = await fetchAll(url(`${root}/adsets`, ADSET_FIELDS, { limit: "50" }), context, "adsets");
    const knownCampaigns = new Set(campaigns.map((c) => String(c.id)));
    const unknown = [...new Set(adSets.map((s) => String(s.campaign_id)).filter((id) => !knownCampaigns.has(id)))];
    if (unknown.length) {
      const stored = await db(`meta_campaigns?select=campaign_id&campaign_id=in.(${unknown.join(",")})`) as Row[];
      for (const r of stored) knownCampaigns.add(String(r.campaign_id));
    }
    const storable = adSets.filter((s) => knownCampaigns.has(String(s.campaign_id)));
    result.ad_sets_skipped_missing_campaign = adSets.length - storable.length;
    result.ad_sets = await upsert("meta_ad_sets", storable.map(normalizeAdSet), "ad_set_id");

    // Creatives of ads that delivered in the last 45 days (small set), each fetched individually.
    const since = shiftDay(isoDate(new Date()), -45);
    const insightAds = await db(`meta_insights_daily?select=ad_id&level=eq.ad&ad_account_id=eq.${ACCOUNT_ID}&date_start=gte.${since}&limit=10000`) as Row[];
    const adIds = [...new Set(insightAds.map((r) => String(r.ad_id)).filter((id) => /^\d+$/.test(id)))];
    let creativeIds: string[] = [];
    for (let i = 0; i < adIds.length; i += 100) {
      const rows = await db(`meta_ads?select=creative_id&ad_id=in.(${adIds.slice(i, i + 100).join(",")})`) as Row[];
      creativeIds.push(...rows.map((r) => String(r.creative_id ?? "")).filter((id) => /^\d+$/.test(id)));
    }
    creativeIds = [...new Set(creativeIds)].slice(0, 80);
    const fetched: Row[] = [];
    for (const id of creativeIds) {
      if (Date.now() - started > 100_000) { result.creatives_skipped_time = Number(result.creatives_skipped_time) + 1; continue; }
      let row: Row | null = null;
      try { row = await metaFetch(url(id, CREATIVE_FIELDS), 2); }
      catch {
        try { row = await metaFetch(url(id, CREATIVE_BASE_FIELDS), 2); result.creatives_reduced_fields = Number(result.creatives_reduced_fields) + 1; }
        catch { result.creative_errors = Number(result.creative_errors) + 1; }
      }
      if (!row?.id) continue;
      const igId = row.effective_instagram_media_id;
      const hasCopy = row.body || ((row.object_story_spec as Row | undefined)?.link_data as Row | undefined)?.message;
      if (!hasCopy && typeof igId === "string" && /^\d+$/.test(igId)) {
        try {
          row._instagram_media = await metaFetch(url(igId, INSTAGRAM_MEDIA_FIELDS), 1);
          result.instagram_captions = Number(result.instagram_captions) + 1;
        } catch { /* token may lack Instagram permission; keep the creative without a caption */ }
      }
      fetched.push(row);
      context.rowsReceived += 1;
    }
    result.creatives = await upsert("meta_creatives", fetched.map(normalizeCreative), "creative_id");

    const rowsUpserted = Number(result.campaigns) + Number(result.ad_sets) + Number(result.creatives);
    await patch("meta_sync_runs", `id=eq.${syncRun.id}`, {
      status: "succeeded", completed_at: new Date().toISOString(),
      rows_received: context.rowsReceived, rows_upserted: rowsUpserted, pages_received: context.pagesReceived,
      metadata: { mode: "structure_refresh", ...result },
    });
    return { ok: true, mode: "structure_refresh", sync_run_id: syncRun.id, ...result, seconds: Math.round((Date.now() - started) / 1000) };
  } catch (error) {
    await patch("meta_sync_runs", `id=eq.${syncRun.id}`, {
      status: "failed", completed_at: new Date().toISOString(),
      rows_received: context.rowsReceived, pages_received: context.pagesReceived,
      error_code: error instanceof HttpError ? String(error.status) : "UNEXPECTED",
      error_message: redact(error instanceof Error ? error.message : String(error)),
      metadata: { mode: "structure_refresh", ...result },
    });
    throw error;
  }
}

async function run(request: Row): Promise<Row> {
  if (request.mode === "structure_refresh") return structureRefresh();
  if(request.mode==="geo_region_batch") return geoBatch("region");
  if(request.mode==="geo_comscore_market_batch") return geoBatch("comscore_market");
  if(request.mode==="ads_batch") return dataBatch("ads");
  if(request.mode==="insights_batch") return dataBatch("insights");
  if (request.mode === "creatives_batch") return creativeBatch();
  if (request.mode === "diagnose_creatives") return diagnoseCreatives();
  const mode = String(request.mode ?? "incremental");
  if (!["objects", "insights", "incremental", "backfill"].includes(mode)) {
    throw new HttpError(400, "mode must be objects, insights, incremental, or backfill");
  }
  const since = String(request.since ?? dateDaysAgo(mode === "backfill" ? 90 : 7));
  const until = String(request.until ?? dateDaysAgo(0));
  if (!/^\d{4}-\d{2}-\d{2}$/.test(since) || !/^\d{4}-\d{2}-\d{2}$/.test(until) || since > until) {
    throw new HttpError(400, "since/until must be valid YYYY-MM-DD values with since <= until");
  }
  const link = await connection();
  const syncType = mode === "objects" ? "objects" : mode === "backfill" ? "bootstrap" : "insights";
  const syncRun = await insertReturning("meta_sync_runs", {
    connection_id: link.id,
    sync_type: syncType,
    status: "running",
    requested_since: mode === "objects" ? null : since,
    requested_until: mode === "objects" ? null : until,
    api_version: API_VERSION,
    metadata: { mode },
  });
  const context: PageContext = {
    syncRunId: String(syncRun.id), endpoint: "", rowsReceived: 0, pagesReceived: 0,
  };
  let rowsUpserted = 0;
  try {
    if (mode === "objects" || mode === "incremental" || mode === "backfill") {
      rowsUpserted += await syncObjects(context);
    }
    if (mode !== "objects") rowsUpserted += await syncInsights(context, since, until);
    const completedAt = new Date().toISOString();
    await patch("meta_sync_runs", `id=eq.${syncRun.id}`, {
      status: "succeeded",
      completed_at: completedAt,
      rows_received: context.rowsReceived,
      rows_upserted: rowsUpserted,
      pages_received: context.pagesReceived,
    });
    await patch("meta_connections", `id=eq.${link.id}`, {
      api_version: API_VERSION,
      last_successful_sync_at: completedAt,
    });
    return {
      ok: true,
      sync_run_id: syncRun.id,
      mode,
      since: mode === "objects" ? null : since,
      until: mode === "objects" ? null : until,
      rows_received: context.rowsReceived,
      rows_upserted: rowsUpserted,
      pages_received: context.pagesReceived,
    };
  } catch (error) {
    await patch("meta_sync_runs", `id=eq.${syncRun.id}`, {
      status: "failed",
      completed_at: new Date().toISOString(),
      rows_received: context.rowsReceived,
      rows_upserted: rowsUpserted,
      pages_received: context.pagesReceived,
      error_code: error instanceof HttpError ? String(error.status) : "UNEXPECTED",
      error_message: error instanceof Error ? error.message.slice(0, 1000) : String(error).slice(0, 1000),
    });
    throw error;
  }
}

Deno.serve(async (req: Request) => {
  try {
    if (req.method === "GET") return json(200, { ok: true, configured: Boolean(Deno.env.get("META_ACCESS_TOKEN")), api_version: API_VERSION });
    if (req.method !== "POST") return json(405, { error: "Method not allowed" });
    requireTriggerSecret(req);
    const body = await req.json().catch(() => ({})) as Row;
    return json(200, await run(body));
  } catch (error) {
    const status = error instanceof HttpError ? error.status : 500;
    const message = error instanceof Error ? error.message : "Unexpected error";
    console.error(JSON.stringify({ status, message }));
    return json(status, { ok: false, error: message });
  }
});

