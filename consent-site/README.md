# Fruitstand consent page

This is the sign-in and OAuth consent page for Fruitstand's read-only analysis server.
It contains only a Supabase publishable key. Never add database passwords, Meta tokens,
service-role keys, or sync trigger secrets to this project.

## Deploy on your Mac

1. Unzip this folder into Downloads.
2. Open Terminal and run:

```sh
cd ~/Downloads/fruitstand-consent
npx vercel login
npx vercel --prod
```

Choose your Fruitstand Vercel team, create a NEW project named fruitstand-consent,
and use the current directory. Keep the build/output settings from vercel.json.
Send the resulting production URL back to the project chat.

## Remaining configuration

After deployment, set Supabase Authentication > URL Configuration > Site URL to the
production origin (https://your-project.vercel.app). Keep OAuth Authorization Path
as /oauth/consent. OAuth Server and Dynamic OAuth Apps must be enabled.

Create a dedicated user in Supabase Authentication > Users for yourself with a unique
analysis password. This is separate from the dashboard login and database reader.
Add the user's UUID to the Edge Function secret FRUITSTAND_ANALYSIS_USER_IDS.
Do not put a password in that allowlist. The MCP server blocks users outside it.

Verify asymmetric JWT signing is active before connecting the MCP client. Then test
the entire ChatGPT/Claude authorization flow and all three read-only tools.

## Current verification

The frontend bundle builds successfully. OAuth approve/deny method signatures were
checked against the installed SDK. Live login, consent, redirect and MCP calls still
need to be tested after hosting and user configuration.

Sessions are stored in the current browser tab's session storage. Ad data is not
queried by this page. The MCP server owns the access checks and database queries.
