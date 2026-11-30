import { createClient } from '@supabase/supabase-js';
const supabase = createClient('https://jktpfzxxvaernnpxeyqt.supabase.co', 'sb_publishable_H84A5X0DL_Q_sLKbVHQrUQ_MvJBPKlp', {auth:{storage:sessionStorage,detectSessionInUrl:false}});
const $ = id => document.getElementById(id);
const authorizationId = new URL(location.href).searchParams.get('authorization_id');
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
    await render();
  } catch(e) { message(e.message); } finally {button.disabled=false;}
});
$('logout').onclick = async () => {await supabase.auth.signOut(); location.replace('/oauth/consent');};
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
    message('Open your latest invitation or password-reset email to set your password.');
  }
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
      if (error) throw new Error('This link is expired or already used. Ask Shreyas for a new invitation or password-reset email.');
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
