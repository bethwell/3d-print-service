/* Maker Kraft customer accounts: sign-in / create account / forgot password box.
   Used by test.html (order page) and account.html. Needs config.js and supabase-js loaded first.
   Exposes window.MK = { sb, session, profile, open(mode, {onDone, note}), signOut(), refresh(), onChange(fn) } */
(function(){
  const sb = window.supabase.createClient(SITE.SUPABASE_URL, SITE.SUPABASE_KEY);
  const listeners = [];
  const MK = window.MK = { sb, session:null, profile:null, onChange: fn => listeners.push(fn) };
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));

  /* ---------- Styles ---------- */
  const css = document.createElement('style');
  css.textContent = `
  .mk-box [hidden]{display:none!important}
  .mk-back{position:fixed;inset:0;background:rgba(15,15,20,.5);z-index:100;display:none;align-items:flex-start;justify-content:center;padding:6vh 14px;overflow:auto}
  .mk-back.show{display:flex}
  .mk-box{background:var(--surface,#fff);color:var(--ink,#1b1b1f);border-radius:16px;width:100%;max-width:400px;padding:22px;box-shadow:0 20px 60px rgba(0,0,0,.25);position:relative}
  .mk-box h3{margin:0 0 4px;font-family:"Space Grotesk",Inter,sans-serif;font-size:21px}
  .mk-box .mk-sub{color:var(--muted,#6b6a70);font-size:13.5px;margin:0 0 12px}
  .mk-tabs{display:flex;gap:4px;background:var(--surface-2,#f0eee9);border-radius:10px;padding:4px;margin:6px 0 10px}
  .mk-tabs button{flex:1;border:0;background:none;border-radius:8px;padding:8px;font:inherit;font-weight:600;font-size:14px;cursor:pointer;color:var(--muted,#6b6a70)}
  .mk-tabs button[aria-pressed="true"]{background:var(--surface,#fff);color:var(--ink,#1b1b1f);box-shadow:0 1px 3px rgba(0,0,0,.08)}
  .mk-box label{display:block;font-size:12.5px;font-weight:600;margin:10px 0 5px;color:var(--muted,#6b6a70)}
  .mk-box input[type=text],.mk-box input[type=email],.mk-box input[type=password],.mk-box input[type=tel]{width:100%;padding:10px 12px;border:1px solid var(--line,#e3e0d9);border-radius:10px;background:var(--surface,#fff);color:inherit;font:inherit;outline:none;box-sizing:border-box}
  .mk-box input:focus{border-color:var(--accent,#ff6b2c);box-shadow:0 0 0 3px var(--accent-soft,#fff0e8)}
  .mk-go{width:100%;margin-top:16px;border:0;border-radius:10px;padding:12px;font:inherit;font-weight:700;background:var(--accent,#ff6b2c);color:#fff;cursor:pointer}
  .mk-go:disabled{opacity:.55;cursor:wait}
  .mk-link{border:0;background:none;color:var(--accent,#ff6b2c);font:inherit;font-size:13.5px;font-weight:600;cursor:pointer;padding:0}
  .mk-row{display:flex;justify-content:space-between;align-items:center;margin-top:12px;font-size:13.5px}
  .mk-show{display:flex!important;align-items:center;gap:6px;font-weight:500!important;color:var(--ink,#1b1b1f)!important}
  .mk-err{color:#c9372c;font-size:13.5px;margin-top:10px;min-height:1em}
  .mk-ok{background:#e4f6ee;color:#145c40;border-radius:10px;padding:10px 12px;font-size:14px;margin-top:10px}
  .mk-x{position:absolute;top:12px;right:12px;border:0;background:none;font-size:22px;line-height:1;cursor:pointer;color:var(--muted,#6b6a70)}
  @media (prefers-color-scheme: dark){.mk-ok{background:#163a2c;color:#9fe3c4}}`;
  document.head.appendChild(css);

  /* ---------- Box ---------- */
  const back = document.createElement('div'); back.className = 'mk-back';
  back.innerHTML = `<div class="mk-box" role="dialog" aria-modal="true" aria-labelledby="mkTitle">
    <button class="mk-x" type="button" aria-label="Close">×</button>
    <h3 id="mkTitle">Your ${esc(SITE.BRAND)} account</h3>
    <p class="mk-sub" id="mkNote"></p>
    <div class="mk-tabs"><button type="button" data-m="signin">Sign in</button><button type="button" data-m="signup">Create account</button></div>
    <form id="mkForm" novalidate>
      <div data-only="signup"><label for="mkName">Full name</label><input id="mkName" type="text" autocomplete="name" maxlength="120"></div>
      <div data-only="signup"><label for="mkPhone">WhatsApp / phone</label><input id="mkPhone" type="tel" autocomplete="tel" placeholder="07XX XXX XXX" maxlength="40"></div>
      <div data-only="signin signup forgot"><label for="mkEmail">Email</label><input id="mkEmail" type="email" autocomplete="email" maxlength="200"></div>
      <div data-only="signin signup newpw"><label for="mkPw">Password</label><input id="mkPw" type="password" autocomplete="current-password" minlength="8"></div>
      <div data-only="signup newpw"><label for="mkPw2">Type the password again</label><input id="mkPw2" type="password" autocomplete="new-password"></div>
      <div data-only="signup newpw"><label class="mk-show"><input type="checkbox" id="mkShow"> Show passwords</label></div>
      <div data-only="code"><label for="mkCode">Code from the email</label><input id="mkCode" type="text" inputmode="numeric" autocomplete="one-time-code" maxlength="10" placeholder="6-digit code" style="font-size:22px;letter-spacing:.3em;text-align:center"></div>
      <button class="mk-go" id="mkGo" type="submit">Sign in</button>
      <div class="mk-row" data-only="signin"><button class="mk-link" type="button" id="mkForgot">Forgot password?</button></div>
      <div class="mk-row" data-only="forgot newpw"><button class="mk-link" type="button" id="mkBack">← Back to sign in</button></div>
      <div class="mk-row" data-only="code"><button class="mk-link" type="button" id="mkResend">Send a new code</button><button class="mk-link" type="button" id="mkWrongEmail">Wrong email?</button></div>
      <div class="mk-err" id="mkErr" role="alert"></div>
      <div class="mk-ok" id="mkOk" hidden></div>
    </form>
  </div>`;
  document.body.appendChild(back);
  const $ = id => document.getElementById(id);
  let mode = 'signin', onDone = null, pendingEmail = '';

  function setMode(m){
    mode = m;
    back.querySelectorAll('[data-only]').forEach(el => el.hidden = !el.dataset.only.split(' ').includes(m));
    back.querySelector('.mk-tabs').hidden = !['signin','signup'].includes(m);
    back.querySelectorAll('.mk-tabs button').forEach(b => b.setAttribute('aria-pressed', b.dataset.m === m));
    $('mkGo').textContent = {signin:'Sign in', signup:'Create account', forgot:'Send reset link', newpw:'Save new password', code: MK.onSignupPending ? 'Confirm & send my order' : 'Confirm my email'}[m];
    $('mkTitle').textContent = m === 'forgot' ? 'Reset your password' : m === 'newpw' ? 'Choose a new password' : m === 'code' ? 'Check your email' : `Your ${SITE.BRAND} account`;
    $('mkPw').autocomplete = m === 'signin' ? 'current-password' : 'new-password';
    $('mkErr').textContent = ''; $('mkOk').hidden = true; $('mkGo').disabled = false; $('mkGo').hidden = false;
  }
  back.querySelectorAll('.mk-tabs button').forEach(b => b.onclick = () => setMode(b.dataset.m));
  $('mkForgot').onclick = () => setMode('forgot');
  $('mkBack').onclick = () => setMode('signin');
  $('mkWrongEmail').onclick = () => setMode('signup');
  $('mkResend').onclick = async () => {
    $('mkErr').textContent = '';
    const { error } = await sb.auth.resend({ type:'signup', email: pendingEmail, options:{ emailRedirectTo: MK.returnTo || location.href.split('#')[0] } });
    $('mkNote').textContent = error ? '' : `We've sent a new code to ${pendingEmail}.`;
    if (error) $('mkErr').textContent = friendly(error.message);
  };
  $('mkShow').onchange = e => ['mkPw','mkPw2'].forEach(id => $(id).type = e.target.checked ? 'text' : 'password');
  const close = () => { back.classList.remove('show'); onDone = null; };
  back.querySelector('.mk-x').onclick = close;
  back.addEventListener('click', e => { if (e.target === back) close(); });
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && back.classList.contains('show')) close(); });

  MK.open = (m = 'signin', opts = {}) => {
    onDone = opts.onDone || null;
    $('mkNote').textContent = opts.note || 'Sign in or create a free account to place your order and see all your orders in one place.';
    setMode(m); back.classList.add('show');
    setTimeout(() => (m === 'signup' ? $('mkName') : m === 'newpw' ? $('mkPw') : m === 'code' ? $('mkCode') : $('mkEmail')).focus(), 50);
  };

  const fail = msg => { $('mkErr').textContent = msg; $('mkGo').disabled = false; };
  const okMsg = msg => { $('mkOk').innerHTML = msg; $('mkOk').hidden = false; $('mkGo').hidden = true; };
  const friendly = m => /invalid login/i.test(m) ? 'Wrong email or password.'
    : /email not confirmed/i.test(m) ? 'Please confirm your email first — open the link we emailed you.'
    : /already registered|already exists/i.test(m) ? 'There is already an account with this email. Sign in instead, or use "Forgot password?".'
    : /rate limit|too many/i.test(m) ? 'Too many tries — please wait a few minutes and try again.'
    : m;

  $('mkForm').onsubmit = async e => {
    e.preventDefault(); $('mkErr').textContent = ''; $('mkGo').disabled = true;
    const email = $('mkEmail').value.trim(), pw = $('mkPw').value;
    if (!['newpw','code'].includes(mode) && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return fail('Enter a valid email address.');
    if (mode === 'signin'){
      if (!pw) return fail('Enter your password.');
      const { error } = await sb.auth.signInWithPassword({ email, password: pw });
      if (error) return fail(friendly(error.message));
      const cb = onDone; close(); await refresh(); cb && cb();
    } else if (mode === 'signup'){
      const name = $('mkName').value.trim(), phone = $('mkPhone').value.trim();
      if (!name) return fail('Enter your name.');
      if (phone.replace(/\D/g,'').length < 9) return fail('Enter your WhatsApp or phone number.');
      if (pw.length < 8) return fail('Use a password of at least 8 characters.');
      if (pw !== $('mkPw2').value) return fail("The two passwords don't match.");
      const returnUrl = MK.returnTo || location.href.split('#')[0];
      const { data, error } = await sb.auth.signUp({ email, password: pw,
        options: { data: { name, phone }, emailRedirectTo: returnUrl } });
      if (error) return fail(friendly(error.message));
      if (data.session){ const cb = onDone; close(); await refresh(); cb && cb(); return; }
      // Some setups hide "already registered": an existing email comes back with no identities
      if (data.user && Array.isArray(data.user.identities) && data.user.identities.length === 0)
        return fail('There is already an account with this email. Sign in instead, or use "Forgot password?".');
      pendingEmail = email;
      // Order page: save the order online now (held until the email is confirmed)
      let held = null;
      if (MK.onSignupPending){
        $('mkGo').textContent = 'Saving your order…';
        try { held = await MK.onSignupPending({ userId: data.user.id, email }); }
        catch (err) { held = { error: err.message }; }
      }
      okMsg(held && held.id
        ? `<b>Your order ${esc(held.id)} is saved.</b> We've emailed a link to <b>${esc(email)}</b> — click it (on this phone or any other) and your order goes straight to us. Check your spam folder if you don't see it.`
        : held && held.error
        ? `Your account is created and we've emailed a link to <b>${esc(email)}</b>. We couldn't save your order (${esc(held.error)}) — after you click the link, come back and place it again.`
        : `Almost done! We've emailed a link to <b>${esc(email)}</b>. Click it to confirm your email. Check your spam folder if you don't see it.`);
    } else if (mode === 'code'){
      const token = $('mkCode').value.replace(/\D/g,'');
      if (token.length < 6) return fail('Type the code from the email.');
      const { error } = await sb.auth.verifyOtp({ email: pendingEmail, token, type: 'signup' });
      if (error) return fail(/expired|invalid/i.test(error.message) ? 'That code is wrong or has expired. Check it, or tap "Send a new code".' : friendly(error.message));
      const cb = onDone; close(); await refresh(); cb && cb();
    } else if (mode === 'forgot'){
      const { error } = await sb.auth.resetPasswordForEmail(email, { redirectTo: SITE.SITE_URL + '/account.html' });
      if (error) return fail(friendly(error.message));
      okMsg(`If there's an account for <b>${esc(email)}</b>, we've emailed it a link to choose a new password.`);
    } else if (mode === 'newpw'){
      if (pw.length < 8) return fail('Use a password of at least 8 characters.');
      if (pw !== $('mkPw2').value) return fail("The two passwords don't match.");
      const { error } = await sb.auth.updateUser({ password: pw });
      if (error) return fail(friendly(error.message));
      okMsg('Your new password is saved. You are signed in.');
      setTimeout(close, 1500);
    }
  };

  /* ---------- Session ---------- */
  async function refresh(){
    const { data:{ session } } = await sb.auth.getSession();
    MK.session = session;
    MK.profile = null;
    if (session){
      const { data } = await sb.from('customers').select('name,phone,email').eq('id', session.user.id).maybeSingle();
      MK.profile = data || { name:'', phone:'', email: session.user.email };
    }
    listeners.forEach(fn => { try { fn(MK.session, MK.profile); } catch (e) { console.error(e); } });
  }
  MK.refresh = refresh;
  MK.signOut = async () => { await sb.auth.signOut(); await refresh(); };
  sb.auth.onAuthStateChange((event) => {
    if (event === 'PASSWORD_RECOVERY') setTimeout(() => MK.open('newpw', { note:'Type a new password for your account.' }), 0);
    if (event === 'SIGNED_IN' || event === 'SIGNED_OUT') setTimeout(refresh, 0);
  });
  MK.ready = refresh();
})();
