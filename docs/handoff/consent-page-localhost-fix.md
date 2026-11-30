# Consent page fix: allow localhost redirects (for Claude Code)

**Problem:** the page at `fruitstandconsent.vercel.app/oauth/consent` refuses any return address that isn't `https:`. Claude Code (desktop app and terminal) returns to `http://localhost:<port>/callback`, so its sign-in always fails with "The return address must use HTTPS."

**Fix:** keep requiring HTTPS everywhere, with one exception for loopback addresses (`localhost`, `127.0.0.1`, `[::1]`). This is the standard OAuth rule for apps running on your own computer (RFC 8252). A loopback address can't send the sign-in code to anyone else on the internet.

## The change, in `app.js` (the consent project's source)

Find the function that redirects after approval. In the deployed build it looks like this:

```js
function safeRedirect(url) {           // minified name: Qs
  const target = new URL(url);
  if (target.protocol !== "https:") {
    throw new Error("The return address must use HTTPS.");
  }
  location.assign(target.href);
}
```

Replace it with:

```js
function safeRedirect(url) {
  const target = new URL(url);
  const isLoopback =
    target.protocol === "http:" &&
    ["localhost", "127.0.0.1", "[::1]"].includes(target.hostname);
  if (target.protocol !== "https:" && !isLoopback) {
    throw new Error("The return address must use HTTPS.");
  }
  location.assign(target.href);
}
```

Nothing else changes. ChatGPT and claude.ai still use HTTPS, and the user allowlist still decides who gets data.

## Deploy

Redeploy the `fruitstandconsent` Vercel project from wherever its source lives: a git push if it's connected to GitHub, or `vercel --prod` from the project folder. To check it went live, open `https://fruitstandconsent.vercel.app/app.js` and search for `isLoopback` (or `127.0.0.1`).

## Then reconnect

In the Claude Code terminal, run `/mcp`, choose fruitstand-analysis, then Authenticate, and sign in right away.
