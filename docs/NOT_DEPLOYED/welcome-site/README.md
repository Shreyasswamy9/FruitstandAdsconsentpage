# Fruitstand invitation setup

Prepared locally; not deployed or tested with a real invitation yet.

1. Copy app.js, package.json, package-lock.json, vercel.json and the public folder into your EXISTING fruitstandconsent project folder, replacing those files. Keep its existing .vercel folder so deployment targets the same project.
2. In Terminal, open that existing project folder. Run `npm ci`, then `npm run build`, then `vercel --prod`. Check that the production alias remains https://fruitstandconsent.vercel.app.
3. Open https://fruitstandconsent.vercel.app/welcome. Without an invitation it should ask you to open the latest invitation email. Check /oauth/consent still lets you sign in.
4. In Supabase Authentication email templates, use invite-email.html for Invite user and reset-email.html for Reset password. Keep Site URL https://fruitstandconsent.vercel.app and OAuth Authorization Path /oauth/consent. Add https://fruitstandconsent.vercel.app/welcome to allowed redirect URLs.
5. Configure custom SMTP before inviting ordinary users. Supabase's default email service only sends to Supabase organization team addresses, not everyone in the ChatGPT workspace. Do not grant dashboard membership just to work around this restriction. Disable email-provider click tracking so invitation fragments are preserved.
6. Test first with an email address you control: Authentication > Users > Invite user. Open the invitation, choose a password of at least 12 characters, and verify normal sign-in afterwards. Also verify an expired/used link fails. This flow does not expose service-role keys.
7. Invite each approved person separately. Copy their Supabase Auth user UUID and append it to FRUITSTAND_ANALYSIS_USER_IDS in Edge Function Secrets. Preserve the existing UUIDs and separate with commas. Each invited user needs both an account AND allowlist membership.
8. They add the existing custom OAuth MCP endpoint in ChatGPT (workspace permissions must allow it): https://jktpfzxxvaernnpxeyqt.supabase.co/functions/v1/fruitstand-analysis . They sign in with their own email/password and approve the request.
9. Verify import status and a campaign query from the first recipient's ChatGPT before onboarding everyone else. Removing their UUID from the allowlist blocks future report requests.

No invitations have been sent and no accounts have been created by preparing these files. Do not email passwords or database credentials. A password reset can be sent by the administrator through Supabase; this page supports the reset email template too.

After password setup, report access is still checked by the MCP server. The welcome page does not claim access has been granted. Existing OAuth consent behavior is retained. If the recipient reloads a consumed invitation before saving a password, send a new password-reset email.
