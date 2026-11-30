import postgres from "npm:postgres@3.4.7";

const reply = (body: unknown, status = 200) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply({ error: "Use POST" }, 405);
  const trigger = Deno.env.get("SYNC_TRIGGER_SECRET");
  if (!trigger || req.headers.get("Authorization") !== `Bearer ${trigger}`) {
    return reply({ error: "Unauthorized" }, 401);
  }
  const url = Deno.env.get("FRUITSTAND_READER_DATABASE_URL");
  if (!url) return reply({ error: "Reader database URL is not configured" }, 503);
  let sql: ReturnType<typeof postgres> | undefined;
  try {
    const parsed = new URL(url);
    if (decodeURIComponent(parsed.username) !== "fruitstand_mcp.jktpfzxxvaernnpxeyqt") {
      return reply({ error: "Database URL must use the fruitstand_mcp pooler login" }, 503);
    }
    sql = postgres(url, {
      prepare: false, max: 1, connect_timeout: 10, idle_timeout: 5,
      ssl: { rejectUnauthorized: true },
    });
    const result = await sql.begin("read only", async (tx) => {
      const [identity] = await tx`
        select current_user as database_user,
          current_setting('transaction_read_only') as transaction_read_only,
          has_table_privilege(current_user, 'public.ai_ad_daily', 'SELECT') as can_read_ads,
          has_table_privilege(current_user, 'public.meta_ads', 'INSERT') as can_insert_ads,
          has_table_privilege(current_user, 'public.meta_ads', 'UPDATE') as can_update_ads,
          has_table_privilege(current_user, 'public.meta_ads', 'DELETE') as can_delete_ads
      `;
      if (identity.database_user !== "fruitstand_mcp") throw new Error("WRONG_ROLE");
      const status = await tx`select * from public.ai_import_status order by resource_name`;
      const [coverage] = await tx`
        select count(*)::integer as ad_daily_rows,
          min(report_date)::text as first_date, max(report_date)::text as last_date
        from public.ai_ad_daily
      `;
      return { identity, status, coverage };
    });
    return reply({ ok: true, ...result });
  } catch (error) {
    const code = typeof error?.code === "string" ? error.code : "CONNECTION_OR_QUERY_FAILED";
    // Never return connection strings, passwords, or raw driver errors.
    return reply({ ok: false, error: "Reader connection check failed", code }, 500);
  } finally {
    if (sql) await sql.end({ timeout: 2 }).catch(() => {});
  }
});
