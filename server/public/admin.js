'use strict';
const app = document.getElementById('app');
// Kept for the next visit, or only until the tab closes when “Stay logged in” is off. The password itself is never kept.
const kept = (k) => localStorage.getItem(k) ?? sessionStorage.getItem(k);
let token = kept('rentals-admin'), open = 0, chosen = null, find = '';

/** Text always goes in as text, never as HTML. */
function el(tag, props = {}, ...kids) {
  const [name, ...cls] = tag.split('.'), e = document.createElement(name);
  if (cls.length) e.className = cls.join(' ');
  for (const [k, v] of Object.entries(props)) k.startsWith('on') ? e.addEventListener(k.slice(2), v) : k in e && k !== 'list' ? (e[k] = v) : e.setAttribute(k, v);
  e.append(...kids.flat().filter((k) => k != null && k !== false));
  return e;
}
const ICONS = {
  overview: 'M4 13h6V4H4zM14 20h6v-9h-6zM4 20h6v-3H4zM14 7h6V4h-6z', homes: 'M3 11l9-8 9 8M5 10v10h14V10M10 20v-6h4v6', users: 'M9 11a4 4 0 100-8 4 4 0 000 8zM2 21c0-4 3-6 7-6s7 2 7 6M16 3.5a4 4 0 010 7M18 15c2.500.600 4 2.500 4 6',
  reports: 'M5 21V4h13l-2.500 4.500L18 13H5', updates: 'M12 3v12M7 10l5 5 5-5M4 20h16', settings: 'M4 7h9M19 7h1M4 17h1M11 17h9M16 4.500a2.500 2.500 0 100 5 2.500 2.500 0 000-5zM8 14.500a2.500 2.500 0 100 5 2.500 2.500 0 000-5z', out: 'M9 21H4V3h5M15 16l5-4-5-4M20 12H9',
  search: 'M11 18a7 7 0 100-14 7 7 0 000 14zM16 16l5 5', bell: 'M6 16V11a6 6 0 0112 0v5l2 2H4zM10 21h4', web: 'M12 21a9 9 0 100-18 9 9 0 000 18zM3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18', close: 'M6 6l12 12M18 6L6 18',
  call: 'M5 3h4l2 5-2.500 2a12 12 0 005.500 5.500l2-2.500 5 2v4a2 2 0 01-2 2A16 16 0 013 5a2 2 0 012-2z', rent: 'M7 4h11M7 9h11M7 4h3a5 5 0 010 9H7l7 8', deposit: 'M4 8h16v12H4zM4 8l3-4h10l3 4M12 12v4', size: 'M4 9V4h5M20 15v5h-5M4 4l6 6M20 20l-6-6',
  floor: 'M3 20h5v-5h5v-5h5V5h3', beds: 'M3 19v-8M3 16h18v3M21 16v-2a3 3 0 00-3-3H3M7 8.500h3', days: 'M12 21a9 9 0 100-18 9 9 0 000 18zM12 7v5l3 2', posted: 'M12 5v14M5 12h14',
};
function icon(k) {
  const n = 'http://www.w3.org/2000/svg', v = document.createElementNS(n, 'svg'), p = document.createElementNS(n, 'path');
  v.setAttribute('viewBox', '0 0 24 24'); v.setAttribute('class', 'i'); v.setAttribute('aria-hidden', 'true'); p.setAttribute('d', ICONS[k]); v.append(p);
  return v;
}
const initials = (t) => t.trim().split(/\s+/).slice(0, 2).map((w) => w[0] ?? '').join('').toUpperCase() || '?';
const face = (t, s) => el(`div.face${s ? '.s' : ''}`, { 'aria-hidden': 'true' }, initials(t));

async function call(method, path, body) {
  const r = await fetch(`/admin/api/${path}`, { method, headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body && JSON.stringify(body) });
  const j = await r.json().catch(() => ({ error: 'The server did not answer. Try again.' }));
  if (r.status === 401 && token) { keep(null); start(); }
  if (!r.ok) throw new Error(j.error);
  return j;
}
function keep(t, name, stay) {
  token = t;
  for (const s of [localStorage, sessionStorage]) for (const k of ['rentals-admin', 'rentals-name']) s.removeItem(k);
  if (!t) return;
  const s = stay ? localStorage : sessionStorage;
  s.setItem('rentals-admin', t); s.setItem('rentals-name', name);
}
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
      const r = await call('POST', setup ? 'setup' : 'login', { name: form.elements.name.value, password: form.elements.password.value, code: form.elements.code?.value });
      keep(r.token, r.name, form.elements.stay.checked); shell();
    } catch (e) { err.textContent = e.message; }
  } },
    el('img', { src: '/static/logo.png', alt: '', width: 72, height: 72 }), el('h1', {}, setup ? 'Set up your dashboard' : 'Dashboard login'),
    setup && el('p.sub', {}, 'Use the one-time setup code, then choose your own user name and password.'),
    setup && field('Setup code', { name: 'code', required: true, autocomplete: 'off' }),
    field('User name', { name: 'name', required: true, autocomplete: 'username' }),
    field('Password', { name: 'password', type: 'password', required: true, autocomplete: setup ? 'new-password' : 'current-password', ...(setup ? { minLength: 10 } : {}) }),
    setup && el('p.sub', {}, '10 or more characters.'), el('label.check', {}, el('input', { type: 'checkbox', name: 'stay', checked: true }), 'Stay logged in on this device'), err, el('button.btn', {}, setup ? 'Create admin' : 'Log in'));
  app.replaceChildren(el('div.door', {}, form));
}

const pages = { overview: 'Overview', homes: 'Homes', users: 'People', reports: 'Reports', updates: 'Updates', settings: 'Settings' };
const here = () => (location.hash.slice(1) in pages ? location.hash.slice(1) : 'overview');
let main, map;
function shell() {
  main = el('main');
  const name = kept('rentals-name') ?? 'Admin';
  const q = el('input', { type: 'search', placeholder: 'Search homes', 'aria-label': 'Search homes' });
  const nav = el('nav', { 'aria-label': 'Dashboard' }, el('i.glide', { 'aria-hidden': 'true' }), el('div.brand', {}, el('img', { src: '/static/logo.png', alt: '', width: 36, height: 36 }), el('span', {}, 'Hyderabadi Rentals')),
    Object.entries(pages).map(([k, v]) => el('button', { type: 'button', id: `nav-${k}`, title: v, 'aria-label': v, onclick: () => go(k) }, icon(k), el('span', {}, v))),
    el('button.end', { type: 'button', title: 'Log out', 'aria-label': 'Log out', onclick: async () => { if (!(await ask('Log out?', 'You will need your password next time.', { yes: 'Log out' }))) return; await call('POST', 'logout').catch(() => {}); keep(null); start(); } }, icon('out'), el('span', {}, 'Log out')));
  const top = el('div.top', {}, el('form', { role: 'search', onsubmit: (ev) => { ev.preventDefault(); find = q.value.trim(); q.blur(); go('homes'); } }, icon('search'), q), el('div.gap'),
    el('a.round', { href: '/', target: '_blank', title: 'Open the download page', 'aria-label': 'Open the download page' }, icon('web')), el('button.round', { type: 'button', id: 'bell', title: 'Reports', 'aria-label': 'Reports', onclick: () => go('reports') }, icon('bell')),
    el('div.who', {}, face(name), el('span', {}, name)));
  app.replaceChildren(el('div.shell', {}, nav, el('div.side', {}, top, main)));
  show();
}
/** Slides the green mark to the open page. */
function glide() {
  const b = document.querySelector('nav button[aria-current]'), g = document.querySelector('.glide');
  if (b && g) Object.assign(g.style, { width: `${b.offsetWidth}px`, height: `${b.offsetHeight}px`, transform: `translate(${b.offsetLeft}px, ${b.offsetTop}px)`, opacity: 1 });
}
window.addEventListener('resize', glide);
document.fonts?.ready.then(glide);
/** Numbers count up the first time they show. */
function count(n) {
  const b = el('b', {}, n.toLocaleString('en-IN'));
  if (!n || matchMedia('(prefers-reduced-motion: reduce)').matches) return b;
  const from = performance.now(), step = (t) => {
    const v = Math.min(1, Math.max(0, (t - from) / 700));
    b.textContent = Math.round(n * (1 - (1 - v) ** 3)).toLocaleString('en-IN');
    if (v < 1) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
  return b;
}
const go = (k) => (here() === k && location.hash ? show() : (location.hash = k));
window.addEventListener('hashchange', () => token && main && show());
async function show() {
  const k = here(), mine = ++open;
  for (const p of Object.keys(pages)) document.getElementById(`nav-${p}`)?.toggleAttribute('aria-current', p === k);
  glide();
  // Grey shapes stand in when the answer takes a moment.
  const slow = setTimeout(() => { if (mine !== open) return; map?.remove(); map = null; main.className = ''; main.replaceChildren(el('div.cards', {}, ...Array.from({ length: 6 }, () => el('div.bone'))), el('div.bone.big')); }, 180);
  try {
    const kids = await views[k]();
    clearTimeout(slow);
    if (mine !== open) return;
    map?.remove(); map = null;
    main.className = k === 'overview' ? 'over' : '';
    main.replaceChildren(...(k === 'overview' ? [] : [el('h1', {}, pages[k])]), ...kids.filter(Boolean));
    main.scrollTop = 0;
    main.dispatchEvent(new Event('ready'));
  } catch (e) { clearTimeout(slow); if (mine === open && token) main.replaceChildren(el('h1', {}, pages[k]), el('div.panel', {}, el('p.err', {}, e.message))); }
}
function badge(n) {
  const b = document.getElementById('nav-reports');
  b?.querySelector('em')?.remove();
  if (n) b?.append(el('em', {}, n));
  document.getElementById('bell')?.classList.toggle('dot', n > 0);
}
const none = (t) => el('p.empty', {}, t);

/** A search box, choices and a list that follows them. */
function finder(path, hint, choices, row, empty, kind = 'div.panel', first = '') {
  const list = el(kind), q = el('input', { type: 'search', placeholder: hint, 'aria-label': hint, value: first }), pick = choices && el('select', { 'aria-label': 'Show' }, Object.entries(choices).map(([v, t]) => el('option', { value: v }, t)));
  if (first && pick) pick.value = 'all';
  let turn = 0, wait;
  const load = async () => {
    const t = ++turn;
    try {
      const rows = await call('GET', `${path}?q=${encodeURIComponent(q.value)}${pick ? `&show=${pick.value}` : ''}`);
      if (t !== turn) return;
      list.className = rows.length ? kind.split('.')[1] : 'panel';
      list.replaceChildren(...(rows.length ? rows.map((r) => row(r, load)) : [none(empty)]));
    } catch (e) { toast(e.message); }
  };
  q.addEventListener('input', () => { clearTimeout(wait); wait = setTimeout(load, 250); });
  pick?.addEventListener('change', load);
  load();
  const save = act('Download list', async () => {
    const rows = await call('GET', `${path}?all=1&q=${encodeURIComponent(q.value)}${pick ? `&show=${pick.value}` : ''}`);
    if (rows.length) sheet(path, rows); else toast('Nothing to download.');
  }, '.ghost');
  return [el('div.bar', {}, q, pick, save), list];
}

/** Saves rows as a file for Excel or Google Sheets. */
function sheet(path, rows) {
  const cols = path === 'users' ? { Name: (u) => u.name, Mobile: (u) => u.mobile, Joined: (u) => day(u.created), 'Last here': (u) => day(u.seen), Posts: (u) => u.posts, Blocked: (u) => (u.blocked ? 'Yes' : 'No') }
    : { Title: (h) => h.title, Type: (h) => KINDS[h.cat] ?? h.cat, Size: (h) => h.size, Rent: (h) => h.rent, Deposit: (h) => h.deposit, Area: (h) => h.area, Address: (h) => h.address, Building: (h) => h.building, Number: (h) => h.unit, Floor: (h) => h.floor, Owner: (h) => h.ownerName, Mobile: (h) => h.phone, Posted: (h) => day(h.postedAt), Ends: (h) => day(h.endsAt), Status: (h) => state(h).textContent };
  // A quote mark keeps text that starts like a formula from running in a spreadsheet.
  const cell = (v) => { const t = String(v ?? ''); return `"${(typeof v === 'string' && /^[=+\-@\t\r]/.test(t) ? `'${t}` : t).replaceAll('"', '""')}"`; };
  const csv = [Object.keys(cols).map(cell), ...rows.map((r) => Object.values(cols).map((f) => cell(f(r))))].map((l) => l.join(',')).join('\r\n');
  const a = el('a', { href: URL.createObjectURL(new Blob(['\ufeff', csv], { type: 'text/csv' })), download: `rentals-${path === 'users' ? 'people' : 'homes'}-${new Date().toISOString().slice(0, 10)}.csv` });
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
}

/** Hostels talk about seaters. */
const seat = (z) => ({ Single: '1 seater', '2 sharing': '2 seater', '3 sharing': '3 seater', '4+ sharing': '4+ seater' })[z] ?? z;
const KINDS = { hostel: 'Hostel / PG', room: 'Room', flat: 'Flat', house: 'House', villa: 'Villa', coliving: 'Co-living', guest: 'Guest house' };
const daysLeft = (h) => Math.ceil((h.endsAt - Date.now()) / 864e5);
const shot = (p, cls = '') => el(`img${cls}`, { src: `/photos/${p}`, alt: '', loading: 'lazy' });
function state(h) {
  if (h.hidden) return el('span.tag.bad', {}, 'Hidden');
  if (h.ownerBlocked) return el('span.tag.bad', {}, 'Owner blocked');
  if (h.rented) return el('span.tag', {}, 'Rented');
  if (h.endsAt <= Date.now()) return el('span.tag', {}, 'Ended');
  return h.reports ? el('span.tag.wait', {}, 'Reported') : el('span.tag.ok', {}, 'Live');
}
function card(h, onclick, on) {
  const d = daysLeft(h);
  return el('button.card', { type: 'button', onclick, 'aria-pressed': String(!!on) }, el('div.line', {}, el('b', {}, h.title), state(h)),
    el('div.meta', {}, face(h.ownerName, true), el('span', {}, el('small', {}, h.ownerName), el('strong', {}, `${rupees(h.rent)}, ${h.area}`), el('small', {}, d > 0 ? (d === 1 ? '1 day left' : `${d} days left`) : `Ended ${day(h.endsAt)}`))), shot(h.photos[0]));
}
const pair = (label, value) => el('div.pair', {}, el('small', {}, label), el('b', {}, value));
const fact = (k, value, label) => el('div.fact', {}, icon(k), el('small', {}, label), el('b', {}, value));

/** Everything about one home, in tabs. [again] runs after a change. */
function details(h, again, shut) {
  const send = async (b, t) => { await call('POST', `homes/${h.id}`, b); toast(t); again(); };
  const floor = h.floor || h.floors ? `${h.floor || 'Ground'}${h.floors ? ` of ${h.floors}` : ''}` : 'Not given', d = daysLeft(h);
  const tabs = {
    Home: () => el('div.sum', {}, el('div', {}, pair('Title', h.title), pair('Type', `${KINDS[h.cat] ?? h.cat}, ${seat(h.size)}`), pair('Address', [h.address, h.area].join(', ')), el('div.tags', {}, state(h), h.hidden && el('span.tag.bad', {}, h.hidden), h.reports > 0 && el('span.tag.bad', {}, h.reports === 1 ? '1 report' : `${h.reports} reports`))),
      el('div', {}, el('div.facts', {}, fact('rent', rupees(h.rent), h.cat === 'guest' ? 'A day' : 'Rent'), fact('deposit', h.deposit ? rupees(h.deposit) : 'None', 'Deposit'), fact('size', seat(h.size), 'Size'), fact('floor', floor, 'Floor'), fact('beds', h.beds + h.options.reduce((n, o) => n + o.beds, 0) || (h.rooms.length ? 'Full' : 'Not counted'), 'Free beds'), fact('days', d > 0 ? d : 'Ended', 'Days left')), shot(h.photos[0], '.shot'))),
    Details: () => el('div.two', {}, el('div', {}, pair('Building', h.building || 'Not given'), pair('Room or flat number', h.unit ? `${h.unit} (${h.showUnit ? 'everyone sees it' : 'private'})` : 'Not given'), h.cat === 'guest' ? pair('Check-in and check-out', `${h.checkIn} to ${h.checkOut}`) : null, h.cat === 'guest' ? pair('Full days', h.full.map((d) => day(`${d}T12:00`)).join(', ') || 'None') : null, pair('Furnishing', h.furnishing === 'Semi' ? 'Semi-furnished' : h.furnishing), pair('For', h.tenants)),
      el('div', {}, pair('Maintenance', h.maintenance ? `${rupees(h.maintenance)} a month` : 'None'), h.options.length ? pair('Other room types', h.options.map((o) => `${seat(o.size)} ${rupees(o.rent)}${o.beds ? `, ${o.beds} free` : ''}`).join('; ')) : null, pair('Included', h.amenities.join(', ') || 'Nothing listed'), pair('Viewed and called', `${h.views} viewed, ${h.calls} called`), pair('Posted', when(h.postedAt)), pair('Comes down', when(h.endsAt))), h.about ? pair('About', h.about) : null),
    ...(h.rooms.length ? { Rooms: () => el('div', {}, el('p.sub', { style: 'margin-bottom:10px' }, `${h.rooms.length} rooms, ${h.rooms.reduce((n, r) => n + r.free, 0)} of ${h.rooms.reduce((n, r) => n + r.total, 0)} beds free`),
      el('div.rooms', {}, h.rooms.map((r) => el(`div.room${r.free ? '' : '.full'}`, {}, el('b', {}, r.no), el('small', {}, seat(r.size)), el('span', {}, r.free ? `${r.free} free` : 'Full'))))) } : {}),
    Owner: () => el('div', {}, el('div.row', {}, face(h.ownerName), el('div.grow', {}, el('b', {}, h.ownerName), el('p.sub', {}, `Account +91 ${h.mobile}`), h.phone !== h.mobile && el('p.sub', {}, `On the post +91 ${h.phone}`))),
      el('div.acts', {}, el('a.btn.small', { href: `tel:+91${h.phone}` }, 'Call'), el('a.btn.small.ghost', { href: `https://wa.me/91${h.phone}`, target: '_blank', rel: 'noopener' }, 'WhatsApp'))),
    Photos: () => el('div.shots', {}, h.photos.map((p) => el('a', { href: `/photos/${p}`, target: '_blank', rel: 'noopener', 'aria-label': 'Open photo' }, shot(p)))),
    Actions: () => el('div', {}, el('p.sub', { style: 'margin-bottom:12px' }, 'Changes show in the app at once.'), el('div.acts', {}, act('Extend', () => send({ action: 'extend' }, 'Extended')),
      h.hidden ? act('Show again', () => send({ action: 'show' }, 'Showing again'), '.ghost') : act('Hide', async () => { const r = await ask('Hide this post?', 'The owner sees your reason.', { yes: 'Hide', fields: [field('Reason', { name: 'reason', required: true, minLength: 3, maxLength: 200 })] }); if (r) await send({ action: 'hide', reason: r.reason }, 'Hidden'); }, '.ghost'),
      act('Delete', async () => { if (await ask('Delete this post?', `“${h.title}” will be gone for everyone.`, { yes: 'Delete', bad: true })) await send({ action: 'delete' }, 'Deleted'); }, '.bad'))),
  };
  const body = el('div.body', { role: 'tabpanel' }), bar = el('div.tabs', { role: 'tablist' });
  const turn = (k) => { body.replaceChildren(el('div.swap', {}, tabs[k]())); for (const b of bar.querySelectorAll('[role=tab]')) b.setAttribute('aria-selected', String(b.textContent === k)); };
  bar.append(...Object.keys(tabs).map((k) => el('button', { type: 'button', role: 'tab', onclick: () => turn(k) }, k)), ...(shut ? [el('button.shut', { type: 'button', 'aria-label': 'Close', onclick: shut }, icon('close'))] : []));
  turn('Home');
  return [bar, body];
}
function openHome(h, again) {
  const d = el('dialog.wide', { 'aria-label': h.title, onclose: () => d.remove() });
  d.append(...details(h, () => { d.close(); again(); }, () => d.close()));
  d.addEventListener('click', (ev) => ev.target === d && d.close());
  document.body.append(d); d.showModal();
}

const people = () => finder('users', 'Search name or mobile', null, (u, again) => {
    const send = async (b, t) => { const r = await call('POST', `users/${u.id}`, b); toast(t); again(); return r; };
    return el('div.row', {}, face(u.name), el('div.grow', {}, el('b', {}, u.name), el('p', {}, `+91 ${u.mobile}`), el('p.sub', {}, `Joined ${day(u.created)}, last here ${day(u.seen)}, ${u.posts === 1 ? '1 post' : `${u.posts} posts`}`), u.blocked ? el('span.tag.bad', {}, 'Blocked') : null),
      el('div.acts', {}, u.posts > 0 && btn('See homes', () => { find = u.mobile; go('homes'); }, '.ghost'), act('Reset password', async () => { if (await ask(`Reset the password of ${u.name}?`, 'They are logged out everywhere. Check that it is really them first.', { yes: 'Reset' })) { const r = await send({ action: 'reset' }, 'Password reset'); await ask('New password', `Give this to ${u.name}. It is shown only once.`, { code: r.password, yes: 'Done' }); } }, '.ghost'),
        act('Reset post limit', async () => { if (await ask(`Give ${u.name} a fresh set of posts?`, 'Their count for this period starts again from zero.', { yes: 'Reset limit' })) await send({ action: 'allow' }, 'Limit reset'); }, '.ghost'),
        u.blocked ? act('Unblock', () => send({ action: 'unblock' }, 'Unblocked'), '.ghost') : act('Block', async () => { if (await ask(`Block ${u.name}?`, 'They are logged out and their homes are hidden.', { yes: 'Block', bad: true })) await send({ action: 'block' }, 'Blocked'); }, '.bad')));
  }, 'No people here.');

/** A poster: who they are, how to reach them, their posts, and who looked or called. */
async function openPoster(id) {
  let p;
  try { p = await call('GET', `posters/${id}`); } catch (e) { return toast(e.message); }
  const d = el('dialog.wide', { 'aria-label': p.name, onclose: () => d.remove() }), body = el('div.body', { role: 'tabpanel' }), bar = el('div.tabs', { role: 'tablist' });
  const sum = (k) => p.homes.reduce((n, h) => n + h[k], 0), seen = p.visits.filter((v) => v.kind === 'view'), called = p.visits.filter((v) => v.kind !== 'view');
  const who = (l, none1) => (l.length ? el('div', {}, l.map((v) => el('div.row', {}, face(v.name, true), el('div.grow', {}, el('b', {}, v.name), el('p.sub', {}, `${{ view: 'Viewed', call: 'Called about', whatsapp: 'WhatsApp about' }[v.kind]} ${v.title}${v.n > 1 ? `, ${v.n} times` : ''}`), el('p.sub', {}, when(v.at))), el('a.btn.small.ghost', { href: `tel:+91${v.mobile}` }, 'Call')))) : none(none1));
  const tabs = {
    Posts: () => el('div', {}, p.homes.map((h) => el('div.row', {}, shot(h.photo, '.mini'), el('div.grow', {}, el('b', {}, h.title), el('p.sub', {}, `${KINDS[h.cat] ?? h.cat}, ${rupees(h.rent)}, ${h.area}`), el('p', {}, `${h.views} viewed, ${h.calls} called`)), h.live ? el('span.tag.ok', {}, 'Live') : el('span.tag', {}, 'Not live')))),
    [`Viewed ${seen.length}`]: () => who(seen, 'No one has opened these homes yet.'),
    [`Called ${called.length}`]: () => who(called, 'No calls or WhatsApp messages yet.'),
  };
  const turn = (k) => { body.replaceChildren(el('div.swap', {}, tabs[k]())); for (const b of bar.children) b.setAttribute('aria-selected', String(b.textContent === k)); };
  bar.append(...Object.keys(tabs).map((k) => el('button', { type: 'button', role: 'tab', onclick: () => turn(k) }, k)));
  d.append(el('div.who2', {}, face(p.name), el('div.grow', {}, el('h3', {}, p.name), el('p.sub', {}, `+91 ${p.mobile}, joined ${day(p.created)}`), p.blocked ? el('span.tag.bad', {}, 'Blocked') : null), el('button.round', { type: 'button', 'aria-label': 'Close', onclick: () => d.close() }, icon('close'))),
    el('div.acts.pad', {}, el('a.btn.small', { href: `tel:+91${p.mobile}` }, icon('call'), 'Call'), el('a.btn.small.ghost', { href: `https://wa.me/91${p.mobile}`, target: '_blank', rel: 'noopener' }, 'WhatsApp')),
    el('div.tri.big', {}, [[p.homes.length, 'Posts'], [sum('views'), 'Views'], [sum('calls'), 'Calls']].map(([n, t]) => el('span', {}, el('b', {}, n), el('small', {}, t)))), bar, body);
  turn('Posts');
  d.addEventListener('click', (ev) => ev.target === d && d.close());
  document.body.append(d); d.showModal();
}

const views = {
  async overview() {
    const [o, l] = await Promise.all([call('GET', 'overview'), call('GET', 'homes?show=live')]);
    badge(o.reports);
    let h = l.find((x) => x.id === chosen) ?? l[0];
    const cards = el('div.cards'), box = el('div.map'), float = el('div.float'), pins = new Map();
    const num = (k, n, label, to) => el('button.num', { type: 'button', onclick: () => go(to) }, icon(k), el('span', {}, el('small', {}, label), count(n)));
    const strip = el('div.strip', {}, num('homes', o.live, 'Live homes', 'homes'), num('posted', o.posted, 'New in 7 days', 'homes'), num('days', o.endingSoon, 'End today', 'homes'), num('users', o.users, 'People', 'users'), num('reports', o.reports, 'Open reports', 'reports'), num('updates', o.downloads, 'Downloads', 'updates'));
    const price = (n) => (n >= 1e5 ? `₹${+(n / 1e5).toFixed(1)}L` : `₹${+(n / 1e3).toFixed(1)}k`);
    const mark = (x, on) => L.divIcon({ className: '', iconSize: [0, 0], html: el(`div.pin${on ? '.on' : ''}`, {}, price(x.rent)) });
    // Puts a home in the free part of the map, beside the details.
    const centre = (x, z) => {
      const over = getComputedStyle(float).position === 'absolute';
      return map.unproject(map.project([x.lat, x.lng], z).subtract(over ? [Math.min(float.offsetWidth, box.offsetWidth * .6) / 2, 20] : [0, 20]), z);
    };
    const pick = (x, fly) => {
      if (pins.has(h?.id)) pins.get(h.id).setIcon(mark(h, false)).setZIndexOffset(0);
      h = x; chosen = x.id;
      // The chosen home is always among the cards.
      const six = l.slice(0, 6);
      if (!six.includes(x)) six.splice(5, 1, x);
      if (cards.childElementCount) cards.classList.add('set');
      cards.replaceChildren(...six.map((y) => card(y, () => pick(y, true), y === x)));
      float.replaceChildren(...details(x, show));
      pins.get(x.id)?.setIcon(mark(x, true)).setZIndexOffset(1000);
      const z = Math.max(map.getZoom(), 13);
      if (fly) map.flyTo(centre(x, z), z, { duration: .7 });
    };
    main.addEventListener('ready', () => {
      if (!box.isConnected) return;
      map = L.map(box, { zoomControl: false }).setView([17.43, 78.43], 11);
      L.control.zoom({ position: 'bottomright' }).addTo(map);
      L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { maxZoom: 19, attribution: '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>' }).addTo(map);
      for (const x of l) pins.set(x.id, L.marker([x.lat, x.lng], { icon: mark(x, false), title: x.title, alt: x.title }).addTo(map).on('click', () => pick(x)));
      if (h) { pick(h); map.setView(centre(h, 13), 13, { animate: false }); }
    }, { once: true });
    if (!l.length) return [el('div.mapbox', {}, box, strip, el('div.nothing', {}, el('h3', {}, 'No live homes yet'), el('p.sub', {}, 'When someone posts a home in the app, it shows here on the map.')))];
    return [cards, el('div.mapbox', {}, box, strip, float)];
  },
  homes: async () => {
    const first = find; find = '';
    return finder('homes', 'Search title, area, owner or mobile', { live: 'Live now', hidden: 'Hidden', rented: 'Rented out', expired: 'Ended', all: 'All homes' }, (h, again) => card(h, () => openHome(h, again)), 'No homes here.', 'div.cards', first);
  },
  users: async () => {
    const posters = await call('GET', 'posters');
    const square = (p) => el('button.poster', { type: 'button', onclick: () => openPoster(p.id) }, face(p.name), el('b', {}, p.name), el('small', {}, p.live === 1 ? '1 live post' : `${p.live} live posts`),
      el('div.tri', {}, [[p.posts, 'Posts'], [p.views, 'Views'], [p.calls, 'Calls']].map(([n, t]) => el('span', {}, el('b', {}, n), el('small', {}, t)))));
    return [posters.length ? el('div', {}, el('h2', {}, 'Who posted'), el('div.posters', {}, posters.map(square)), el('h2', {}, 'Everyone')) : null, ...people()];
  },
  async reports() {
    const l = await call('GET', 'reports');
    badge(l.filter((r) => !r.done).length);
    return [l.length ? el('div.panel', {}, l.map((r) => el('div.row', {}, el('div.grow', {}, el('b', {}, r.title), el('p', {}, r.reason), el('p.sub', {}, `${r.byName ?? 'Someone'}, ${r.byMobile ?? ''}, ${when(r.at)}`), el('div.tags', {}, r.done ? el('span.tag', {}, 'Closed') : el('span.tag.wait', {}, 'Open'), r.hidden && el('span.tag.bad', {}, 'Post hidden'), r.gone && el('span.tag', {}, 'Post deleted'))),
      !r.done && el('div.acts', {}, !r.gone && !r.hidden && act('Hide post', async () => { await call('POST', `homes/${r.home}`, { action: 'hide', reason: r.reason.slice(0, 200) }); await call('POST', `reports/${r.id}`, {}); toast('Post hidden'); go('reports'); }, '.bad'), act('Close report', async () => { await call('POST', `reports/${r.id}`, {}); go('reports'); }, '.ghost'))))) : el('div.panel', {}, none('No reports. People can report a post from its page in the app.'))];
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
    return [el('p.sub', { style: 'margin-bottom:14px' }, 'The newest version is what the download page gives out. People with an older app are asked to update when they open it. The version and build number must match the APK.'),
      el('div.cols', {}, el('div.panel', {}, el('h2', {}, 'New version'), form), el('div.panel', {}, el('h2', {}, 'Versions'),
      ...(l.length ? l.map((r, i) => el('div.row', {}, el('div.grow', {}, el('b', {}, `Version ${r.version}`), el('p.sub', {}, `Build ${r.build}, ${Math.round(r.size / 1e6)} MB, ${when(r.at)}`), r.notes && el('p', {}, r.notes), el('div.tags', {}, i === 0 && el('span.tag.ok', {}, 'Current'), r.required && el('span.tag.wait', {}, 'Must update'))),
        el('div.acts', {}, act(r.required ? 'Make optional' : 'Make required', async () => { await call('POST', `releases/${r.build}`, { required: !r.required }); go('updates'); }, '.ghost'), act('Remove', async () => { if (await ask(`Remove version ${r.version}?`, i === 0 ? 'The version before it becomes the current one.' : '', { yes: 'Remove', bad: true })) { await call('POST', `releases/${r.build}`, { remove: true }); go('updates'); } }, '.bad')))) : [none('No version yet.')])))];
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
    const o = await call('GET', 'overview');
    return [el('div.cols', {}, el('div.panel', {}, el('h2', {}, 'Rules and messages'), form), el('div', {}, el('div.panel', {}, el('h2', {}, 'Your password'), pass),
      el('div.panel', {}, el('h2', {}, 'Recent changes'), ...(o.activity.length ? o.activity.map((a) => el('div.row', {}, el('div.grow', {}, a.what), el('p.sub', {}, when(a.at)))) : [none('What you change here will be listed.')]))))];
  },
};
start();
