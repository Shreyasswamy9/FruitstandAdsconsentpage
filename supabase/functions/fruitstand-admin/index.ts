// fruitstand-admin: copy-a-link onboarding for Fruitstand Analysis. No email is sent.
// Only a signed-in, verified user whose email is an ACTIVE ADMIN in fruitstand_analysis_access can call it.
// Actions: list, invite (approve + one-time setup link), link (new setup/reset link), update (role / active).
// Deploy with gateway Verify JWT OFF: this function validates the caller's Supabase session itself.
import { createClient } from "npm:@supabase/supabase-js@2.116.0";

const SITE = "https://fruitstandconsent.vercel.app";
const ROLES = ["read", "write", "admin"];
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const cors = {
  "Access-Control-Allow-Origin": SITE,
  "Access-Control-Allow-Headers": "authorization, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" } });

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false, autoRefreshToken: false },
});

async function setupLink(email: string) {
  // invite creates the user if new; an existing user gets a password-reset (recovery) link instead.
  let type: "invite" | "recovery" = "invite";
  let res = await admin.auth.admin.generateLink({ type: "invite", email });
  if (res.error) {
    type = "recovery";
    res = await admin.auth.admin.generateLink({ type: "recovery", email });
  }
  const hash = res.data?.properties?.hashed_token;
  if (res.error || !hash) throw res.error ?? new Error("No token returned");
  return { email, type, link: `${SITE}/welcome#token_hash=${encodeURIComponent(hash)}&type=${type}` };
}

async function accessRow(email: string) {
  const { data, error } = await admin.from("fruitstand_analysis_access").select("email,role,active").eq("email", email).maybeSingle();
  if (error) throw error;
  return data;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "POST") return reply({ error: "Use POST" }, 405);

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return reply({ error: "Sign in first." }, 401);
  const { data: auth, error: authError } = await admin.auth.getUser(token);
  const user = auth?.user;
  if (authError || !user?.email || !user.email_confirmed_at) return reply({ error: "Sign in first." }, 401);
  const me = user.email.trim().toLowerCase();

  let action = "unknown";
  try {
    const mine = await accessRow(me);
    if (!mine?.active || mine.role !== "admin") return reply({ error: "Only admins can manage access." }, 403);

    const body = await req.json().catch(() => null) as Record<string, unknown> | null;
    if (!body) return reply({ error: "Bad request." }, 400);
    action = String(body.action ?? "");

    if (action === "list") {
      const { data, error } = await admin.from("fruitstand_analysis_access")
        .select("email,role,active,note,added_at").order("added_at");
      if (error) throw error;
      return reply({ me, people: data });
    }

    const email = String(body.email ?? "").trim().toLowerCase();
    if (!EMAIL.test(email) || email.length > 254) return reply({ error: "Enter a valid email address." }, 400);

    if (action === "invite") {
      const role = ROLES.includes(String(body.role)) ? String(body.role) : "read";
      const note = body.note ? String(body.note).slice(0, 200) : null;
      const { error } = await admin.rpc("fruitstand_admin_set_access",
        { p_actor: me, p_email: email, p_role: role, p_active: true, p_note: note });
      if (error) throw error;
      return reply(await setupLink(email));
    }

    if (action === "link") {
      const row = await accessRow(email);
      if (!row?.active) return reply({ error: "Approve this person first." }, 400);
      return reply(await setupLink(email));
    }

    if (action === "update") {
      if (email === me) return reply({ error: "You can't change your own access." }, 400);
      if (!(await accessRow(email))) return reply({ error: "That person isn't on the access list." }, 404);
      let role: string | null = null;
      if (body.role !== undefined) {
        if (!ROLES.includes(String(body.role))) return reply({ error: "Unknown role." }, 400);
        role = String(body.role);
      }
      const active = typeof body.active === "boolean" ? body.active : null;
      const { error } = await admin.rpc("fruitstand_admin_set_access",
        { p_actor: me, p_email: email, p_role: role, p_active: active, p_note: null });
      if (error) throw error;
      return reply({ ok: true });
    }

    return reply({ error: "Unknown action." }, 400);
  } catch (e) {
    console.error(JSON.stringify({ action, message: e instanceof Error ? e.message : String(e) }));
    return reply({ error: "Request failed. Try again." }, 500);
  }
});
