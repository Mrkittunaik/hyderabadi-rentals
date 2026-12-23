'use strict';
const app = document.getElementById('app');
let token = sessionStorage.getItem('rentals-admin'), page = 'overview', open = 0;

/** Text always goes in as text, never as HTML. */
function el(tag, props = {}, ...kids) {
  const [name, ...cls] = tag.split('.'), e = document.createElement(name);
  if (cls.length) e.className = cls.join(' ');
  for (const [k, v] of Object.entries(props)) k.startsWith('on') ? e.addEventListener(k.slice(2), v) : k in e && k !== 'list' ? (e[k] = v) : e.setAttribute(k, v);
  e.append(...kids.flat().filter((k) => k != null && k !== false));
  return e;
}
async function call(method, path, body) {
  const r = await fetch(`/admin/api/${path}`, { method, headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body && JSON.stringify(body) });
  const j = await r.json().catch(() => ({ error: 'The server did not answer. Try again.' }));
  if (r.status === 401 && token) { keep(null); start(); }
  if (!r.ok) throw new Error(j.error);
  return j;
}
function keep(t) { token = t; t ? sessionStorage.setItem('rentals-admin', t) : sessionStorage.removeItem('rentals-admin'); }
let timer;
function toast(t) {
  const e = document.getElementById('toast');
  e.textContent = t; e.className = 'on';
  clearTimeout(timer); timer = setTimeout(() => (e.className = ''), 2600);
}
const rupees = (n) => `₹${n.toLocaleString('en-IN')}`;
const day = (t) => new Date(t).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' });
const when = (t) => new Date(t).toLocaleString('en-IN', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' });
const field = (label, props = {}, tag = 'input') => el('label', {}, label, el(tag, props));
const btn = (label, onclick, cls = '') => el(`button.btn.small${cls}`, { type: 'button', onclick }, label);
/** Runs work with the button held, and shows what went wrong. */
const act = (label, work, cls) => btn(label, async (ev) => {
  const b = ev.currentTarget;
  b.disabled = true;
  try { await work(); } catch (e) { toast(e.message); }
  b.disabled = false;
}, cls);

/** A small question. Gives the form values, or null. */
function ask(title, text, { yes = 'OK', bad = false, fields = [], code } = {}) {
  return new Promise((done) => {
    const d = el('dialog', { onclose: () => { done(d.returnValue === 'yes' ? Object.fromEntries(new FormData(f)) : null); d.remove(); } });
    const f = el('form', { method: 'dialog' }, el('h3', {}, title), text && el('p.sub', {}, text), code && el('code', {}, code), fields,
      el(code ? 'div' : 'div.two', {}, !code && el('button.btn.ghost', { type: 'button', onclick: () => d.close() }, 'Cancel'), el(`button.btn${bad ? '.bad' : ''}`, { value: 'yes' }, yes)));
    d.append(f); document.body.append(d); d.showModal();
  });
}

async function start() {
  if (token) return shell();
  let setup = false;
  try { setup = (await call('GET', 'state')).setup; } catch {}
  const err = el('p.err', { role: 'alert' });
  const form = el('form', { onsubmit: async (ev) => {
    ev.preventDefault(); err.textContent = '';
    try {
      const r = await call('POST', setup ? 'setup' : 'login', Object.fromEntries(new FormData(form)));
      keep(r.token); shell();
    } catch (e) { err.textContent = e.message; }
  } },
    el('img', { src: '/static/logo.png', alt: '', width: 72, height: 72 }), el('h1', {}, setup ? 'Set up your dashboard' : 'Dashboard login'),
    setup && el('p.sub', {}, 'Use the one-time setup code, then choose your own user name and password.'),
    setup && field('Setup code', { name: 'code', required: true, autocomplete: 'off' }),
    field('User name', { name: 'name', required: true, autocomplete: 'username' }),
    field('Password', { name: 'password', type: 'password', required: true, autocomplete: setup ? 'new-password' : 'current-password', ...(setup ? { minLength: 10 } : {}) }),
    setup && el('p.sub', {}, '10 or more characters.'), err, el('button.btn', {}, setup ? 'Create admin' : 'Log in'));
  app.replaceChildren(el('div.door', {}, form));
}

const pages = { overview: 'Overview', homes: 'Homes', users: 'People', reports: 'Reports', updates: 'App updates', settings: 'Settings' };
let main;
function shell() {
  main = el('main');
  const nav = el('nav', { 'aria-label': 'Dashboard' }, el('div.brand', {}, el('img', { src: '/static/logo.png', alt: '', width: 32, height: 32 }), 'Hyderabadi Rentals'),
    Object.entries(pages).map(([k, v]) => el('button', { type: 'button', id: `nav-${k}`, onclick: () => go(k) }, v)),
    el('button.end', { type: 'button', onclick: async () => { await call('POST', 'logout').catch(() => {}); keep(null); start(); } }, 'Log out'));
  app.replaceChildren(el('div.shell', {}, nav, main));
  go(page);
}
async function go(k) {
  page = k;
  const mine = ++open;
  for (const p of Object.keys(pages)) document.getElementById(`nav-${p}`)?.toggleAttribute('aria-current', p === k);
  try {
    const kids = await views[k]();
    if (mine === open) main.replaceChildren(el('h1', {}, pages[k]), ...kids.filter(Boolean));
  } catch (e) { if (mine === open && token) main.replaceChildren(el('h1', {}, pages[k]), el('p.err', {}, e.message)); }
}
const none = (t) => el('p.empty', {}, t);

/** A search box, choices and a list that follows them. */
function finder(path, hint, choices, row, empty) {
  const list = el('div.list'), q = el('input', { type: 'search', placeholder: hint, 'aria-label': hint }), pick = choices && el('select', { 'aria-label': 'Show' }, Object.entries(choices).map(([v, t]) => el('option', { value: v }, t)));
  let turn = 0, wait;
  const load = async () => {
    const t = ++turn;
    try {
      const rows = await call('GET', `${path}?q=${encodeURIComponent(q.value)}${pick ? `&show=${pick.value}` : ''}`);
      if (t === turn) list.replaceChildren(...(rows.length ? rows.map((r) => row(r, load)) : [none(empty)]));
    } catch (e) { toast(e.message); }
  };
  q.addEventListener('input', () => { clearTimeout(wait); wait = setTimeout(load, 250); });
  pick?.addEventListener('change', load);
  load();
  return [el('div.bar', {}, q, pick), list];
}

const views = {
  async overview() {
    const o = await call('GET', 'overview');
    const rep = document.getElementById('nav-reports');
    rep.replaceChildren('Reports', ...(o.reports ? [el('i', {}, o.reports)] : []));
    const num = (n, label, small, to) => el(to ? 'button.num' : 'div.num', to ? { type: 'button', onclick: () => go(to) } : {}, el('b', {}, n.toLocaleString('en-IN')), el('span', {}, label), el('small', {}, small));
    return [
      el('div.nums', {}, num(o.live, 'Live homes', `${o.endingSoon} end within a day`, 'homes'), num(o.posted, 'Posted', 'in the last 7 days'), num(o.users, 'People', `${o.newUsers} new in 7 days`, 'users'), num(o.active, 'Active people', 'in the last 7 days'), num(o.reports, 'Open reports', 'waiting for you', 'reports'), num(o.downloads, 'App downloads', o.release ? `version ${o.release.version} is out` : 'no version yet', 'updates')),
      el('h2', {}, 'Recent changes'),
      o.activity.length ? el('div.list', {}, o.activity.map((a) => el('div.row', {}, el('div.grow', {}, a.what), el('p.sub', {}, `${a.admin}, ${when(a.at)}`)))) : none('What you change here will be listed.'),
    ];
  },
  homes: async () => finder('homes', 'Search title, area, owner or mobile', { live: 'Live now', hidden: 'Hidden', rented: 'Rented out', expired: 'Expired', all: 'All' }, (h, again) => {
    const over = h.endsAt <= Date.now(), days = Math.ceil((h.endsAt - Date.now()) / 864e5);
    const send = async (b, t) => { await call('POST', `homes/${h.id}`, b); toast(t); again(); };
    return el('div.row', {}, el('img', { src: `/photos/${h.photos[0]}`, alt: '', loading: 'lazy' }),
      el('div.grow', {}, el('b', {}, h.title), el('p', {}, `${rupees(h.rent)} a month, ${h.size}, ${h.area}`), el('p.sub', {}, [h.building, h.unit && `No. ${h.unit}`, h.address].filter(Boolean).join(', ')), el('p.sub', {}, `${h.ownerName}, ${h.mobile}`),
        h.hidden ? el('span.tag.bad', {}, `Hidden: ${h.hidden}`) : h.rented ? el('span.tag', {}, 'Rented out') : over ? el('span.tag', {}, `Ended ${day(h.endsAt)}`) : el(`span.tag.${days <= 2 ? 'wait' : 'ok'}`, {}, days === 1 ? '1 day left' : `${days} days left`),
        h.ownerBlocked && el('span.tag.bad', {}, 'Owner blocked'), h.reports > 0 && el('span.tag.bad', {}, h.reports === 1 ? '1 report' : `${h.reports} reports`)),
      el('div.acts', {}, act('Extend', () => send({ action: 'extend' }, 'Extended'), '.ghost'),
        h.hidden ? act('Show again', () => send({ action: 'show' }, 'Showing again'), '.ghost') : act('Hide', async () => { const r = await ask('Hide this post?', 'The owner sees your reason.', { yes: 'Hide', fields: [field('Reason', { name: 'reason', required: true, minLength: 3, maxLength: 200 })] }); if (r) await send({ action: 'hide', reason: r.reason }, 'Hidden'); }, '.ghost'),
        act('Delete', async () => { if (await ask('Delete this post?', `“${h.title}” will be gone for everyone.`, { yes: 'Delete', bad: true })) await send({ action: 'delete' }, 'Deleted'); }, '.bad')));
  }, 'No homes here.'),
  users: async () => finder('users', 'Search name or mobile', null, (u, again) => {
    const send = async (b, t) => { const r = await call('POST', `users/${u.id}`, b); toast(t); again(); return r; };
    return el('div.row', {}, el('div.grow', {}, el('b', {}, u.name), el('p', {}, `+91 ${u.mobile}`), el('p.sub', {}, `Joined ${day(u.created)}, last here ${day(u.seen)}, ${u.posts === 1 ? '1 post' : `${u.posts} posts`}`), u.blocked ? el('span.tag.bad', {}, 'Blocked') : null),
      el('div.acts', {}, act('Reset password', async () => { if (await ask(`Reset the password of ${u.name}?`, 'They are logged out everywhere. Check that it is really them first.', { yes: 'Reset' })) { const r = await send({ action: 'reset' }, 'Password reset'); await ask('New password', `Give this to ${u.name}. It is shown only once.`, { code: r.password, yes: 'Done' }); } }, '.ghost'),
        act('Reset post limit', async () => { if (await ask(`Give ${u.name} a fresh set of posts?`, 'Their count for this period starts again from zero.', { yes: 'Reset limit' })) await send({ action: 'allow' }, 'Limit reset'); }, '.ghost'),
        u.blocked ? act('Unblock', () => send({ action: 'unblock' }, 'Unblocked'), '.ghost') : act('Block', async () => { if (await ask(`Block ${u.name}?`, 'They are logged out and their homes are hidden.', { yes: 'Block', bad: true })) await send({ action: 'block' }, 'Blocked'); }, '.bad')));
  }, 'No people here.'),
  async reports() {
    const l = await call('GET', 'reports');
    return [l.length ? el('div.list', {}, l.map((r) => el('div.row', {}, el('div.grow', {}, el('b', {}, r.title), el('p', {}, r.reason), el('p.sub', {}, `${r.byName ?? 'Someone'}, ${r.byMobile ?? ''}, ${when(r.at)}`), r.done ? el('span.tag', {}, 'Closed') : el('span.tag.wait', {}, 'Open'), r.hidden && el('span.tag.bad', {}, 'Post hidden'), r.gone && el('span.tag', {}, 'Post deleted')),
      !r.done && el('div.acts', {}, !r.gone && !r.hidden && act('Hide post', async () => { await call('POST', `homes/${r.home}`, { action: 'hide', reason: r.reason.slice(0, 200) }); await call('POST', `reports/${r.id}`, {}); toast('Post hidden'); go('reports'); }, '.bad'), act('Close report', async () => { await call('POST', `reports/${r.id}`, {}); go('reports'); }, '.ghost'))))) : none('No reports. People can report a post from its page in the app.')];
  },
  async updates() {
    const l = await call('GET', 'releases'), next = (l[0]?.build ?? 0) + 1, err = el('p.err', { role: 'alert' }), bar = el('progress', { max: 100, value: 0, hidden: true });
    const form = el('form.form', { onsubmit: (ev) => {
      ev.preventDefault(); err.textContent = '';
      const f = new FormData(form), file = f.get('file'), b = form.querySelector('button');
      const x = new XMLHttpRequest();
      x.open('POST', `/admin/api/releases?${new URLSearchParams({ version: f.get('version'), build: f.get('build'), notes: f.get('notes'), required: f.get('required') ? '1' : '0' })}`);
      x.setRequestHeader('Authorization', `Bearer ${token}`);
      x.upload.onprogress = (p) => (bar.value = (p.loaded / p.total) * 100);
      x.onloadend = () => {
        b.disabled = false; bar.hidden = true;
        let j = {}; try { j = JSON.parse(x.responseText); } catch {}
        if (x.status !== 200) return void (err.textContent = j.error ?? 'The upload stopped. Try again.');
        toast(`Version ${j.version} is out`); go('updates');
      };
      b.disabled = true; bar.hidden = false; x.send(file);
    } },
      field('APK file', { name: 'file', type: 'file', accept: '.apk', required: true }),
      el('div.two', {}, field('Version', { name: 'version', placeholder: '1.2.1', required: true, pattern: '\\d+\\.\\d+\\.\\d+' }), field('Build number', { name: 'build', type: 'number', min: next, value: next, required: true })),
      field('What’s new', { name: 'notes', maxLength: 1000 }, 'textarea'),
      el('label.check', {}, el('input', { name: 'required', type: 'checkbox' }), 'Everyone must update to keep using the app'), err, bar, el('button.btn', {}, 'Publish update'));
    return [el('p.sub', {}, 'The newest version is what the download page gives out. People with an older app are asked to update when they open it. The version and build number must match the APK.'),
      el('h2', {}, 'New version'), form, el('h2', {}, 'Versions'),
      l.length ? el('div.list', {}, l.map((r, i) => el('div.row', {}, el('div.grow', {}, el('b', {}, `Version ${r.version}`), el('p.sub', {}, `Build ${r.build}, ${Math.round(r.size / 1e6)} MB, ${when(r.at)}`), r.notes && el('p', {}, r.notes), i === 0 && el('span.tag.ok', {}, 'Current'), r.required && el('span.tag.wait', {}, 'Must update')),
        el('div.acts', {}, act(r.required ? 'Make optional' : 'Make required', async () => { await call('POST', `releases/${r.build}`, { required: !r.required }); go('updates'); }, '.ghost'), act('Remove', async () => { if (await ask(`Remove version ${r.version}?`, i === 0 ? 'The version before it becomes the current one.' : '', { yes: 'Remove', bad: true })) { await call('POST', `releases/${r.build}`, { remove: true }); go('updates'); } }, '.bad'))))) : none('No version yet.')];
  },
  async settings() {
    const s = await call('GET', 'settings'), err = el('p.err', { role: 'alert' }), err2 = el('p.err', { role: 'alert' });
    const check = (name, text) => el('label.check', {}, el('input', { type: 'checkbox', name, checked: s[name] }), text);
    const form = el('form.form', { onsubmit: async (ev) => {
      ev.preventDefault(); err.textContent = '';
      const f = new FormData(form);
      try { await call('PUT', 'settings', { postDays: Number(f.get('postDays')), maxPosts: Number(f.get('maxPosts')), examples: !!f.get('examples'), signups: !!f.get('signups'), notice: f.get('notice'), supportPhone: f.get('supportPhone') }); toast('Saved'); } catch (e) { err.textContent = e.message; }
    } },
      el('div.two', {}, field('Days a post stays up', { name: 'postDays', type: 'number', min: 1, max: 60, value: s.postDays, required: true }), field('Posts allowed in that time', { name: 'maxPosts', type: 'number', min: 1, max: 100, value: s.maxPosts, required: true })),
      el('p.sub', {}, 'New days count for new posts. Posts that are already up keep their end date.'),
      field('Notice on the app’s home page', { name: 'notice', maxLength: 200, value: s.notice, placeholder: 'Leave empty for none' }), field('Help number, for forgotten passwords', { name: 'supportPhone', value: s.supportPhone, inputMode: 'numeric', maxLength: 10, placeholder: '10-digit mobile' }),
      check('examples', 'Show example homes in the app'), check('signups', 'Allow new accounts'), err, el('button.btn', {}, 'Save settings'));
    const pass = el('form.form', { onsubmit: async (ev) => {
      ev.preventDefault(); err2.textContent = '';
      try { await call('POST', 'password', Object.fromEntries(new FormData(pass))); pass.reset(); toast('Password changed'); } catch (e) { err2.textContent = e.message; }
    } }, field('Current password', { name: 'current', type: 'password', required: true, autocomplete: 'current-password' }), field('New password', { name: 'password', type: 'password', required: true, minLength: 10, autocomplete: 'new-password' }), err2, el('button.btn.ghost', {}, 'Change password'));
    return [form, el('h2', {}, 'Your password'), pass];
  },
};
start();
