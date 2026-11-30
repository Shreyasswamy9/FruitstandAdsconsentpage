# Fruitstand Analysis in Claude — rollout

## Part 1 — For Ted (Claude Team Owner): add the connector for the org

1. Go to **claude.ai → Settings → Admin settings → Connectors** (or **Organization settings → Connectors**).
2. Click **Add custom connector**.
   - **Name:** Fruitstand Analysis
   - **Remote MCP server URL:** `https://jktpfzxxvaernnpxeyqt.supabase.co/functions/v1/fruitstand-analysis`
   - **Advanced settings:** leave blank. The server registers Claude automatically.
3. Click **Add**. Everyone on the Team plan can now see the connector, but each person still has to connect it themselves.
4. Test it: under **Settings → Connectors**, click **Connect** on Fruitstand Analysis and sign in on the Fruitstand consent page.
   - If sign-in fails with a redirect error, add `https://claude.ai/api/mcp/auth_callback` and `https://claude.com/api/mcp/auth_callback` in **Supabase → Authentication → URL Configuration → Redirect URLs**.

## Part 2 — Giving a coworker access

Access requires both a Fruitstand Analysis login and a spot on the allowlist:

1. Invite them in **Supabase → Authentication → Users → Invite**. They set a password at the `/welcome` page.
2. Copy their **User UID** from the Users list.
3. Add it to the Edge Function secret **`FRUITSTAND_ANALYSIS_USER_IDS`** (Supabase → Edge Functions → Secrets), keeping the existing format.
4. Tell them to connect it in Claude (Part 3).

People who aren't on the allowlist can finish sign-in but won't get any data. That's intentional.

---

## Part 3 — Team guide (send to the team)

**Meta ads data is now available in Claude.**

**Set up (one time):**
1. Ask Shreyas for a Fruitstand Analysis login if you don't have one.
2. In Claude, go to **Settings → Connectors → Fruitstand Analysis → Connect**, then sign in.
3. In a chat, make sure Fruitstand Analysis is turned on in the tools menu.

**Things to ask:**
- "How did each campaign do last week? Spend, purchases, CPA, ROAS."
- "Top 10 ads by spend this month."
- "Top ads in [campaign name] for November."
- "Compare October vs November ROAS by campaign."
- "Is the Meta data up to date?"

**Keep in mind:**
- **These are Meta-attributed results, not Shopify revenue.** Use them to compare campaigns, not to report sales.
- **Data syncs daily and runs 1–2 days behind.** Yesterday's numbers may still be filling in.
- **Ad copy is the current version**, not necessarily what ran on a past date.
- **It's read-only.** Claude can't change budgets, pause ads, or edit anything in Meta.
- **Double-check numbers before they go in a deck or decision.** Ask Claude which dates and settings it used.
