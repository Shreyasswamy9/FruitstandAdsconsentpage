import { createClient } from '@supabase/supabase-js';
const supabase = createClient('https://jktpfzxxvaernnpxeyqt.supabase.co', 'sb_publishable_H84A5X0DL_Q_sLKbVHQrUQ_MvJBPKlp', {auth:{storage:sessionStorage,detectSessionInUrl:false}});
const $ = id => document.getElementById(id);
const authorizationId = new URL(location.href).searchParams.get('authorization_id');
const isAdminPage = location.pathname === '/admin';
let ready = false;
const message = (text, ok = false) => { $('message').textContent = text; $('message').classList.toggle('ok', ok); };
function go(url) {
  const target = new URL(url);
  const isLoopback =
    target.protocol === 'http:' &&
    ['localhost', '127.0.0.1', '[::1]'].includes(target.hostname);
  if (target.protocol !== 'https:' && !isLoopback) {
    throw new Error('The return address must use HTTPS.');
  }
  location.assign(target.href);
}
async function render() {
  ready = false; $('consent').hidden = true;
  const {data, error} = await supabase.auth.getUser();
  const user = !error && data.user;
  $('login').hidden = Boolean(user); $('account').hidden = !user;
  if (!user) return;
  $('identity').textContent = user.email || 'your account';
  $('user-id').textContent = user.id;
  if (!authorizationId) return;
  $('setup').hidden = true;
  if (!/^[a-zA-Z0-9_-]{1,200}$/.test(authorizationId)) throw new Error('Invalid authorization request. Restart the connection from your assistant.');
  const {data: details, error: issue} = await supabase.auth.oauth.getAuthorizationDetails(authorizationId);
  if (issue || !details) throw new Error('This request is invalid or expired. Restart the connection from ChatGPT or Claude.');
  if (!('authorization_id' in details)) { go(details.redirect_url); return; }
  $('client').textContent = details.client.name || details.client.id || 'Unnamed application';
  $('scopes').textContent = details.scope || 'No additional scopes listed';
  $('redirect').textContent = details.redirect_uri;
  $('consent').hidden = false; ready = true;
}
$('login').addEventListener('submit', async event => {
  event.preventDefault(); message('');
  const button = $('login').querySelector('button'); button.disabled = true;
  try {
    const {error} = await supabase.auth.signInWithPassword({email:$('email').value.trim(),password:$('password').value});
    $('password').value = '';
    if(error) throw new Error('Sign-in failed. Check your analysis email and password.');
    await (isAdminPage ? renderAdmin() : render());
  } catch(e) { message(e.message); } finally {button.disabled=false;}
});
$('logout').onclick = async () => {await supabase.auth.signOut(); location.replace(isAdminPage ? '/admin' : '/oauth/consent');};
async function decide(approve) {
  if (!ready || !authorizationId) return;
  $('approve').disabled = $('deny').disabled = true; message('');
  try {
    const {data,error} = approve
      ? await supabase.auth.oauth.approveAuthorization(authorizationId, {skipBrowserRedirect:true})
      : await supabase.auth.oauth.denyAuthorization(authorizationId, {skipBrowserRedirect:true});
    if(error || !data?.redirect_url) throw new Error('Could not complete the request. Restart the connection from your assistant.');
    go(data.redirect_url);
  } catch(e) {message(e.message); $('approve').disabled=$('deny').disabled=false;}
}
$('approve').onclick=()=>decide(true); $('deny').onclick=()=>decide(false);
// /welcome: invitation and password-reset links carry a token hash in the URL fragment.
// No token is consumed until the recipient explicitly submits their chosen password.
const linkParams = new URLSearchParams(location.hash.slice(1));
let inviteHash = linkParams.get('token_hash');
const inviteType = linkParams.get('type');
if (location.pathname === '/welcome') {
  history.replaceState(null, '', '/welcome');
  $('login').hidden = true;
  $('welcome').hidden = false;
  if (!inviteHash || !['invite','recovery'].includes(inviteType)) {
    $('set-password').hidden = true;
    message('Open the setup link you were sent to set your password.');
  }
} else if (isAdminPage) {
  renderAdmin().catch(e=>message(e.message));
} else {
  render().catch(e=>message(e.message));
}
$('set-password').addEventListener('submit', async event => {
  event.preventDefault();
  const password = $('new-password').value;
  if (password !== $('confirm-password').value) {message('Passwords do not match.'); return;}
  const button = $('set-password').querySelector('button'); button.disabled = true;
  try {
    if (inviteHash) {
      await supabase.auth.signOut({scope:'local'});
      const {error} = await supabase.auth.verifyOtp({token_hash:inviteHash,type:inviteType});
      if (error) throw new Error('This link is expired or already used. Ask Shreyas or Ted for a new setup link.');
      inviteHash = null;
    }
    const {error} = await supabase.auth.updateUser({password});
    if (error) throw new Error('Password could not be saved. Use at least 12 characters and try again.');
    $('new-password').value = $('confirm-password').value = '';
    $('set-password').hidden = true;
    $('onboarding-done').hidden = false;
    message('Your password is saved.', true);
    await supabase.auth.signOut({scope:'local'});
  } catch(e) {message(e.message);} finally {button.disabled=false;}
});
// /admin: copy-a-link onboarding (no email). The fruitstand-admin function re-checks that the caller is an admin.
const ADMIN_FN = 'https://jktpfzxxvaernnpxeyqt.supabase.co/functions/v1/fruitstand-admin';
const ROLE_LABELS = {read: 'Read only (ask questions)', write: 'Read and write', admin: 'Admin (can give access)'};
const ROLE_SHORT = {read: 'Read only', write: 'Read and write', admin: 'Admin'};
async function adminCall(body) {
  const {data: {session}} = await supabase.auth.getSession();
  if (!session) throw new Error('Sign in first.');
  const res = await fetch(ADMIN_FN, {method: 'POST',
    headers: {'Content-Type': 'application/json', Authorization: `Bearer ${session.access_token}`},
    body: JSON.stringify(body)});
  const out = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(out.error || 'Request failed. Try again.');
  return out;
}
function roleSelect(value, disabled, labels = ROLE_LABELS) {
  const select = document.createElement('select');
  for (const [key, label] of Object.entries(labels)) {
    const option = document.createElement('option');
    option.value = key; option.textContent = label; option.selected = key === value;
    select.append(option);
  }
  select.disabled = disabled;
  return select;
}
function showLink(result) {
  $('admin-link-email').textContent = result.email;
  $('admin-link-kind').textContent = result.type === 'invite' ? 'set their password' : 'reset their password';
  $('admin-link').value = result.link;
  $('admin-link-box').hidden = false;
  $('admin-link').focus(); $('admin-link').select();
}
async function loadPeople() {
  const {me, people} = await adminCall({action: 'list'});
  const body = $('admin-people'); body.replaceChildren();
  for (const p of people) {
    const row = document.createElement('tr');
    const self = p.email === me;
    const emailCell = document.createElement('td');
    emailCell.textContent = p.email + (self ? ' (you)' : '');
    if (!p.active) emailCell.className = 'muted';
    const roleCell = document.createElement('td');
    const select = roleSelect(p.role, self || !p.active, ROLE_SHORT);
    select.onchange = () => act(() => adminCall({action: 'update', email: p.email, role: select.value}), `Updated ${p.email}.`);
    roleCell.append(select);
    const actions = document.createElement('td');
    if (p.active) {
      const linkBtn = document.createElement('button');
      linkBtn.type = 'button'; linkBtn.className = 'secondary small-btn'; linkBtn.textContent = 'New setup link';
      linkBtn.onclick = () => act(async () => showLink(await adminCall({action: 'link', email: p.email})), 'Link ready. Copy it below.', false);
      actions.append(linkBtn);
    }
    if (!self) {
      const toggle = document.createElement('button');
      toggle.type = 'button'; toggle.className = 'secondary small-btn';
      toggle.textContent = p.active ? 'Remove access' : 'Restore access';
      toggle.onclick = () => {
        if (p.active && !confirm(`Remove ${p.email}'s access? They will no longer get any reports.`)) return;
        act(() => adminCall({action: 'update', email: p.email, active: !p.active}), p.active ? `Removed ${p.email}.` : `Restored ${p.email}.`);
      };
      actions.append(toggle);
    }
    row.append(emailCell, roleCell, actions);
    body.append(row);
  }
}
async function act(work, done, reload = true) {
  message('');
  try { await work(); if (reload) await loadPeople(); message(done, true); }
  catch (e) { message(e.message); }
}
async function renderAdmin() {
  const {data, error} = await supabase.auth.getUser();
  const user = !error && data.user;
  $('login').hidden = Boolean(user); $('account').hidden = !user;
  if (!user) { message('Sign in with your Fruitstand Analysis login to manage access.'); return; }
  $('identity').textContent = user.email || 'your account';
  $('user-id').textContent = user.id;
  $('setup').hidden = true;
  try { await loadPeople(); $('admin').hidden = false; message(''); }
  catch (e) { $('admin').hidden = true; message(e.message); }
}
if (isAdminPage) {
  $('admin-role').replaceWith(Object.assign(roleSelect('read', false), {id: 'admin-role'}));
  $('admin-invite').addEventListener('submit', event => {
    event.preventDefault();
    const email = $('admin-email').value.trim();
    act(async () => {
      showLink(await adminCall({action: 'invite', email, role: $('admin-role').value}));
      $('admin-email').value = '';
    }, `${email} is approved. Copy the link below and send it to them.`);
  });
  $('admin-copy').onclick = async () => {
    const field = $('admin-link'), button = $('admin-copy');
    field.focus(); field.select(); field.setSelectionRange(0, field.value.length);
    let copied = false;
    try { copied = document.execCommand('copy'); } catch { copied = false; }  // synchronous: Safari allows it in the click
    if (!copied && navigator.clipboard) {
      try { await navigator.clipboard.writeText(field.value); copied = true; } catch { copied = false; }
    }
    button.textContent = copied ? 'Copied!' : 'Press Cmd+C';
    if (!copied) field.select();
    setTimeout(() => { button.textContent = 'Copy link'; }, 2500);
  };
}
