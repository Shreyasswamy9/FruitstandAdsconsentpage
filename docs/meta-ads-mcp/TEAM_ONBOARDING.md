# Claude + Meta ads at Fruitstand — onboarding

There are two Claude connectors. Most people only need the first one.

| Connector | What it does | Who gets it |
|---|---|---|
| **Fruitstand Analysis** | Answers questions about our Meta ads (spend, ROAS, top ads, funnel). Cannot change anything. | Everyone approved |
| **Meta Ads** (Meta's official) | Can build and manage ads in our Meta account. | Only people Shreyas/Ted approve |

✅ = we tested this step · 🟡 = expected, not yet tested with a real teammate

---

## Part A — Owner-only setup (Shreyas / Ted)

1. **Set Meta's safety rules first** (Ted — needs full control of the business portfolio). 🟡
   - Meta Business Suite → **Settings** → under *Integrations* → **Ads MCP server** → select ad account **33400844**.
   - Set **Budgets set above this amount** → *Blocked* → enter the max (e.g. $50).
   - Decide whether **Create campaigns** stays *Allowed*.
   - Expected screen: a list of actions with *Allowed / Blocked*; "Limited" appears next to *Take actions in this ad account* once something is blocked.
   - If *Ads MCP server* isn't there, the account doesn't have the feature yet.
2. **Set an account spending limit** (Ads Manager → Billing/Payment settings → *Account spending limit*). This is the hard ceiling on total spend. 🟡
3. **Add the connectors in Claude** (Team Owner): claude.ai → Settings → Admin settings → Connectors → **Add custom connector**.
   - Fruitstand Analysis: `https://jktpfzxxvaernnpxeyqt.supabase.co/functions/v1/fruitstand-analysis` ✅ (works in Claude Code; claude.ai path 🟡)
   - Meta Ads: `https://mcp.facebook.com/ads` 🟡 — add only after step 1.
4. **Give people access**
   - Fruitstand Analysis: `https://fruitstandconsent.vercel.app/admin` → enter email → *Read only* → **Approve and create link** → send them the link. ✅
   - Meta Ads: give the person a role on ad account 33400844 (and the Page/Instagram if they'll create ads) in Meta Business Settings. Without it, Meta refuses their actions. 🟡

---

## Part B — Teammate: ask questions (Fruitstand Analysis)

1. Open the setup link Shreyas or Ted sent you → choose a password (12+ characters) → you'll see **"Your password is saved."** ✅
2. In Claude: **Settings → Connectors → Fruitstand Analysis → Connect**. 🟡
3. A Fruitstand page opens → sign in with your email + new password → **Approve access**. ✅
4. In a new chat, turn on Fruitstand Analysis and ask: *"Is the Meta data up to date? Then summarize last week's campaign performance."* ✅

It's read-only and 1–2 days behind. It can't change budgets or ads.

---

## Part C — Approved teammate: build ads (Meta Ads)

Only if Shreyas/Ted gave you Meta ad-account access.

1. In Claude: **Settings → Connectors → Meta Ads → Connect**. 🟡
2. Facebook opens → log in → on the permissions screen, select the **Fruitstand** business, ad account **33400844**, Page **Fruitstandny**, Instagram **@fruitstandny** → approve. ✅ (tested in Claude Code)
3. Ask Claude to build a **draft**, e.g. *"Using the Flagship Tote image, create a paused draft campaign for the tote with a $5/day ad set and show me the preview."* Everything is created paused/draft. ✅
4. Review the preview. **Turning an ad on spends money** — only do it if you're authorized, and Claude will ask you to confirm. Never auto-approve "activate". 🟡

Rules of the road: use approved images/videos and product links only; no invented discounts or claims; check the preview before anything goes live; name tests with "ZZ TEST" and delete them after.
