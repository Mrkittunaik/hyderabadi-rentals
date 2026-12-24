import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { createServer } from 'node:http';
import { existsSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';

process.env.DATA_DIR = mkdtempSync(join(tmpdir(), 'rentals-'));
/** Stands in for Razorpay: makes orders, and lists the payments the tests put there. */
const bank = { orders: 0, paid: {}, captures: 0, down: false };
const razor = createServer(async (req, res) => {
  let b = '';
  for await (const d of req) b += d;
  const say = (s, j) => res.writeHead(s, { 'content-type': 'application/json' }).end(JSON.stringify(j)), path = req.url.split('?')[0];
  if (bank.down) return res.destroy();
  if (req.headers.authorization !== `Basic ${Buffer.from('rzp_live_abc123:right-secret-1').toString('base64')}` && req.headers.authorization !== `Basic ${Buffer.from('rzp_test_abc123:test-secret-11').toString('base64')}`) return say(401, { error: { description: 'Authentication failed' } });
  if (req.method === 'POST' && path === '/v1/orders') { const j = JSON.parse(b); return say(200, { id: `order_${++bank.orders}`, ...j }); }
  if (path === '/v1/orders') return say(200, { items: [] });
  const cap = /^\/v1\/payments\/(\w+)\/capture$/.exec(path), of = /^\/v1\/orders\/(\w+)\/payments$/.exec(path);
  if (cap) { bank.captures++; const p = Object.values(bank.paid).flat().find((x) => x.id === cap[1]); p.status = 'captured'; return say(200, p); }
  if (of) return say(200, { items: bank.paid[of[1]] ?? [] });
  say(404, { error: { description: 'no' } });
});
await new Promise((ok) => razor.listen(0, ok));
process.env.RAZORPAY_URL = `http://127.0.0.1:${razor.address().port}`;
/** The same for Cashfree. */
const free = { orders: {}, paid: {} };
const cash = createServer(async (req, res) => {
  let b = '';
  for await (const d of req) b += d;
  const say = (s, j) => res.writeHead(s, { 'content-type': 'application/json' }).end(JSON.stringify(j)), m = /^\/orders\/([\w-]+)(\/payments)?$/.exec(req.url);
  if (req.headers['x-client-secret'] !== 'cash-secret-1') return say(401, { message: 'authentication Failed' });
  if (req.method === 'POST') { const j = JSON.parse(b); free.orders[j.order_id] = j; return say(200, { order_id: j.order_id, payment_session_id: 'session_1' }); }
  if (m?.[2]) return say(200, free.paid[m[1]] ?? []);
  say(404, { message: 'order not found' });
});
await new Promise((ok) => cash.listen(0, ok));
process.env.CASHFREE_URL = `http://127.0.0.1:${cash.address().port}`;
const { server, db, DATA, upkeep, catchUp } = await import('../server.mjs');
let base;
before(() => new Promise((ok) => server.listen(0, () => ((base = `http://127.0.0.1:${server.address().port}`), ok()))));
after(() => { for (const s of [razor, cash]) { s.close(); s.closeAllConnections(); } server.close(); server.closeAllConnections(); db.close(); });

const call = async (method, path, { token, body, raw, ip, dev, build, sign, head } = {}) => {
  const r = await fetch(base + path, { method, headers: { ...(token ? { authorization: `Bearer ${token}` } : {}), ...(ip ? { 'x-forwarded-for': ip } : {}), ...(sign ? { 'x-razorpay-signature': sign } : {}), ...head, ...(dev ? { 'x-device': dev } : {}), ...(build ? { 'x-app-build': String(build) } : {}) }, body: raw ?? (body ? JSON.stringify(body) : undefined) });
  return { status: r.status, body: await r.json() };
};
const JPG = Buffer.concat([Buffer.from('ffd8ffe000104a464946', 'hex'), Buffer.alloc(400)]);
const home = (photos, more = {}) => ({ cat: 'flat', title: 'Bright 2 BHK', about: '', rent: 20000, deposit: 40000, maintenance: 0, size: '2 BHK', furnishing: 'Semi', tenants: 'Family', amenities: ['Lift'], photos, area: 'Madhapur', address: 'Behind the park', lat: 17.449, lng: 78.391, phone: '9876543210', building: 'Lake View', unit: '302', showUnit: false, floor: 3, floors: 5, ...more });
const join1 = async (name, mobile) => (await call('POST', '/api/signup', { ip: `10.1.0.${mobile.slice(-2)}`, body: { name, mobile, password: 'secret12' } })).body;
const photo = async (token) => (await call('POST', '/api/photos', { token, raw: JPG })).body.id;
let asha, ravi, boss, first;
/** More posts without the tick, as a running plan would give. */
const giveLimit = (user, posts, rooms) => db.prepare("INSERT INTO plans(user, plan, price, state, at, starts, ends, days, posts, rooms) VALUES (?, 'm1', 49, 'on', 1, 1, ?, 30, ?, ?)").run(user, Date.now() + 9e9, posts, rooms);

test('sign up, log in, wrong password, taken number', async () => {
  asha = await join1('Asha', '9876543210');
  ravi = await join1('Ravi', '9876543211');
  assert.equal(asha.user.name, 'Asha');
  assert.equal((await call('POST', '/api/signup', { body: { name: 'Copy', mobile: '9876543210', password: 'secret12' } })).status, 409);
  assert.equal((await call('POST', '/api/login', { body: { mobile: '9876543210', password: 'nope' } })).status, 401);
  assert.equal((await call('POST', '/api/login', { body: { mobile: '9000000000', password: 'nope' } })).status, 401);
  assert.equal((await call('POST', '/api/login', { body: { mobile: '9876543210', password: 'secret12' } })).status, 200);
  assert.equal((await call('POST', '/api/signup', { body: { name: 'X y', mobile: '12345', password: 'secret12' } })).status, 400);
  assert.equal((await call('GET', '/api/sync')).status, 401);
  assert.doesNotMatch(readFileSync(join(DATA, 'rentals.db')).toString('latin1') , /secret12/);
});

test('a post reaches others, without its private number', async () => {
  const p = await photo(asha.token), r = await call('POST', '/api/homes', { token: asha.token, body: home([p]) });
  first = r.body.id;
  assert.equal(r.status, 200);
  assert.deepEqual([r.body.left, r.body.roomsLeft, r.body.config.maxPosts], [4, 4, 5]);
  assert.equal(r.body.mine[0].unit, '302');
  const seen = (await call('GET', '/api/sync', { token: ravi.token })).body.homes[0];
  assert.equal(seen.title, 'Bright 2 BHK');
  assert.equal(seen.unit, '');
  assert.equal(seen.building, 'Lake View');
  assert.equal(seen.endsAt - seen.postedAt, 7 * 86400e3);
  assert.equal((await fetch(`${base}/photos/${p}`)).status, 200);
});

test('others cannot change it, or use its photos', async () => {
  const p = JSON.parse(db.prepare('SELECT data FROM homes').get().data).photos;
  for (const [m, x] of [['PUT', ''], ['DELETE', ''], ['POST', '/rented']]) assert.equal((await call(m, `/api/homes/${first}${x}`, { token: ravi.token, body: home(p) })).status, 404);
  assert.equal((await call('POST', '/api/homes', { token: ravi.token, body: home(p) })).status, 400);
});

test('one hostel, a price for each kind of room', async () => {
  const p = [await photo(asha.token)], hostel = { cat: 'hostel', size: '3 sharing', beds: 2 };
  const post = (options) => call('POST', '/api/homes', { token: asha.token, body: home(p, { ...hostel, options }) });
  for (const bad of [[{ size: '3 sharing', rent: 9000 }], [{ size: '2 BHK', rent: 9000 }], [{ size: 'Single', rent: '9000' }], [{ size: 'Single', rent: 9000 }, { size: 'Single', rent: 8000 }], [null]]) assert.equal((await post(bad)).status, 400, JSON.stringify(bad));
  const r = await post([{ size: 'Single', rent: 14000, beds: 1 }, { size: '2 sharing', rent: 9000 }]);
  assert.deepEqual(r.body.mine[0].options, [{ size: 'Single', rent: 14000, beds: 1 }, { size: '2 sharing', rent: 9000, beds: 0 }]);
  assert.deepEqual(r.body.mine[1].options, []);
  await call('DELETE', `/api/homes/${r.body.id}`, { token: asha.token });
  db.prepare('DELETE FROM homes WHERE id = ?').run(r.body.id);
});

test('rooms with numbers: beds are counted, full rooms stay, bad ones are refused', async () => {
  const p = [await photo(asha.token)], base1 = { cat: 'hostel', size: 'Single', rent: 12000, beds: 9, options: [{ size: '3 sharing', rent: 7000, beds: 9 }, { size: '4+ sharing', rent: 5000 }] };
  const post = (rooms) => call('POST', '/api/homes', { token: asha.token, body: home(p, { ...base1, rooms }) });
  const ok = { no: '101', size: '3 sharing', free: 2 };
  for (const bad of [[{ ...ok, free: 4 }], [{ ...ok, free: -1 }], [{ ...ok, no: '' }], [ok, ok], [{ ...ok, size: '2 sharing' }], [{ no: '9', size: '4+ sharing', free: 1 }], [{ no: '9', size: '4+ sharing', free: 7, total: 6 }], [null]]) assert.equal((await post(bad)).status, 400, JSON.stringify(bad));
  const r = await post([{ no: '110', size: '3 sharing', free: 1 }, { no: '20', size: 'Single', free: 0 }, ok, { no: 'G1', size: '4+ sharing', total: 6, free: 5 }]);
  const id = r.body.id, seen = async () => (await call('GET', '/api/sync', { token: ravi.token })).body.homes.find((h) => h.id === id);
  let h = await seen();
  assert.deepEqual(h.rooms.map((x) => [x.no, x.free, x.total]), [['20', 0, 1], ['101', 2, 3], ['110', 1, 3], ['G1', 5, 6]]);
  assert.deepEqual([h.beds, ...h.options.map((o) => o.beds)], [0, 3, 5]);
  const rooms = h.rooms.map((x) => (x.no === '101' ? { ...x, free: 0 } : x));
  assert.equal((await call('POST', `/api/homes/${id}/rooms`, { token: ravi.token, body: { rooms } })).status, 404);
  assert.equal((await call('POST', `/api/homes/${id}/rooms`, { token: asha.token, body: { rooms: [] } })).status, 400);
  assert.equal((await call('POST', `/api/homes/${id}/rooms`, { token: asha.token, body: { rooms } })).status, 200);
  h = await seen();
  assert.deepEqual([h.options[0].beds, h.rooms.length, h.rent], [1, 4, 12000]);
  db.prepare('DELETE FROM homes WHERE id = ?').run(id);
  db.prepare('DELETE FROM publishes WHERE rowid = (SELECT MAX(rowid) FROM publishes)').run();
});

test('a guest house keeps its days and times', async () => {
  const p = [await photo(asha.token)], day = (n) => new Date(Date.now() + n * 86400e3).toISOString().slice(0, 10), guest = { cat: 'guest', size: 'Double room', rent: 900 };
  const post = (more) => call('POST', '/api/homes', { token: asha.token, body: home(p, { ...guest, ...more }) });
  for (const bad of [{ checkIn: '25:00' }, { checkOut: '9:00' }, { full: ['2026-02-31'] }, { full: ['tomorrow'] }, { full: [5] }, { rent: 50 }, { size: '2 BHK' }]) assert.equal((await post(bad)).status, 400, JSON.stringify(bad));
  const r = await post({ checkIn: '13:30', full: [day(3), day(1), day(3), '2020-01-01'] }), id = r.body.id;
  const seen = async () => (await call('GET', '/api/sync', { token: ravi.token })).body.homes.find((h) => h.id === id);
  let h = await seen();
  assert.deepEqual([h.checkIn, h.checkOut, h.full], ['13:30', '11:00', [day(1), day(3)]]);
  assert.equal((await call('POST', `/api/homes/${id}/days`, { token: ravi.token, body: { full: [] } })).status, 404);
  assert.equal((await call('POST', `/api/homes/${id}/days`, { token: asha.token, body: { checkOut: '99' } })).status, 400);
  assert.equal((await call('POST', `/api/homes/${id}/days`, { token: asha.token, body: { full: [day(2)] } })).status, 200);
  h = await seen();
  assert.deepEqual([h.checkIn, h.full, h.rent], ['13:30', [day(2)], 900]);
  assert.equal((await call('POST', `/api/homes/${first}/days`, { token: asha.token, body: { full: [] } })).status, 400);
  db.prepare('DELETE FROM homes WHERE id = ?').run(id);
  db.prepare('DELETE FROM publishes WHERE rowid = (SELECT MAX(rowid) FROM publishes)').run();
});

test('bad posts are refused', async () => {
  const p = [await photo(asha.token)];
  for (const bad of [{ rent: -5 }, { rent: '20000' }, { cat: 'castle' }, { size: 'Single' }, { lat: 28.6, lng: 77.2 }, { lat: 'x' }, { photos: [] }, { photos: ['../../etc/passwd'] }, { phone: '1' }, { title: 'x' }]) assert.equal((await call('POST', '/api/homes', { token: asha.token, body: home(p, bad) })).status, 400, JSON.stringify(bad));
  assert.equal((await call('POST', '/api/photos', { token: asha.token, raw: Buffer.from('<svg onload=alert(1)>') })).status, 400);
  assert.equal((await fetch(`${base}/static/..%2f..%2fserver.mjs`)).status, 404);
  assert.equal((await fetch(`${base}/static/%2e%2e/server.mjs`)).status, 404);
});

test('edit keeps the end date, rented hides, seven days ends it', async () => {
  const p = JSON.parse(db.prepare('SELECT data FROM homes').get().data).photos, before = db.prepare('SELECT ends FROM homes WHERE id = ?').get(first).ends;
  const e = await call('PUT', `/api/homes/${first}`, { token: asha.token, body: home(p, { rent: 21000, showUnit: true }) });
  assert.equal(e.body.mine[0].endsAt, before);
  assert.equal((await call('GET', '/api/sync', { token: ravi.token })).body.homes[0].unit, '302');
  await call('POST', `/api/homes/${first}/rented`, { token: asha.token, body: { rented: true } });
  assert.equal((await call('GET', '/api/sync', { token: ravi.token })).body.homes.length, 0);
  await call('POST', `/api/homes/${first}/rented`, { token: asha.token, body: { rented: false } });
  db.prepare('UPDATE homes SET ends = ? WHERE id = ?').run(Date.now() - 1, first);
  const r = (await call('GET', '/api/sync', { token: asha.token })).body;
  assert.equal(r.homes.length, 0);
  assert.equal(r.mine.length, 1);
  assert.equal((await call('PUT', `/api/homes/${first}`, { token: asha.token, body: home(p) })).status, 409);
});

test('five places free, ten with a plan, even at the same moment; deleting gives a place back', async () => {
  const p = [await photo(ravi.token)];
  const free = await Promise.all(Array.from({ length: 8 }, (_, i) => call('POST', '/api/homes', { token: ravi.token, body: home(p, { unit: `f${i}` }) })));
  assert.deepEqual(free.map((r) => r.status).sort(), [200, 200, 200, 200, 200, 409, 409, 409]);
  assert.match(free.find((r) => r.status === 409).body.error, /5 places up at a time/);
  for (const r of free) if (r.status === 200) { await call('DELETE', `/api/homes/${r.body.id}`, { token: ravi.token }); db.prepare('DELETE FROM homes WHERE id = ?').run(r.body.id); }
  giveLimit(ravi.user.id, 10, 5);
  const got = await Promise.all(Array.from({ length: 14 }, (_, i) => call('POST', '/api/homes', { token: ravi.token, body: home(p, { unit: `${i}` }) })));
  assert.equal(got.filter((r) => r.status === 200).length, 10);
  assert.ok((await call('GET', '/api/sync', { token: ravi.token })).body.nextAt > Date.now());
  assert.equal((await call('DELETE', `/api/homes/${got.find((r) => r.status === 200).body.id}`, { token: ravi.token })).body.left, 1);
  const again = await call('POST', '/api/homes', { token: ravi.token, body: home(p, { unit: '99' }) });
  assert.equal(again.status, 200);
  await call('DELETE', `/api/homes/${again.body.id}`, { token: ravi.token });
});

test('admin setup works once, and a user token is not enough', async () => {
  const code = readFileSync(join(DATA, 'setup-code.txt'), 'utf8').trim(), body = { name: 'owner', password: 'long-enough-1' };
  assert.equal((await call('GET', '/admin/api/overview', { token: asha.token })).status, 401);
  assert.equal((await call('POST', '/admin/api/setup', { body: { ...body, code: 'x' } })).status, 403);
  boss = (await call('POST', '/admin/api/setup', { body: { ...body, code } })).body.token;
  assert.ok(boss);
  assert.equal((await call('POST', '/admin/api/setup', { body: { ...body, name: 'other', code } })).status, 409);
  assert.equal((await call('GET', '/api/sync', { token: boss })).status, 401);
  const o = (await call('GET', '/admin/api/overview', { token: boss })).body;
  assert.deepEqual([o.users, o.live], [2, 9]);
});

test('views and calls are counted for each poster', async () => {
  const h = (await call('GET', '/admin/api/homes?show=live', { token: boss })).body[0], visit = (token, kind) => call('POST', `/api/homes/${h.id}/visit`, { token, body: { kind } });
  assert.equal((await visit(asha.token, 'stare')).status, 400);
  assert.equal((await call('POST', `/api/homes/${h.id}/visit`, { body: { kind: 'view' } })).status, 401);
  for (const k of ['view', 'view', 'call', 'whatsapp', 'call']) assert.equal((await visit(asha.token, k)).status, 200);
  await visit(ravi.token, 'view'); // the owner
  const p = (await call('GET', '/admin/api/posters', { token: boss })).body.find((x) => x.id === ravi.user.id);
  assert.deepEqual([p.posts, p.live, p.views, p.calls], [9, 9, 1, 2]);
  const d = (await call('GET', `/admin/api/posters/${ravi.user.id}`, { token: boss })).body;
  assert.deepEqual(d.visits.map((v) => [v.name, v.kind, v.n]).sort(), [['Asha', 'call', 2], ['Asha', 'view', 2], ['Asha', 'whatsapp', 1]]);
  assert.deepEqual([d.homes.find((x) => x.id === h.id).views, d.homes.length], [1, 9]);
  assert.equal((await call('GET', `/admin/api/posters/${ravi.user.id}`, { token: asha.token })).status, 401);
});

test('admin hides, blocks, resets and changes the rules', async () => {
  assert.equal((await call('GET', '/admin/api/users?all=1', { token: boss })).body.length, 2);
  assert.equal((await call('GET', '/admin/api/homes?all=1&q=9876543211', { token: boss })).body.length, 9);
  const h = (await call('GET', '/admin/api/homes?show=live', { token: boss })).body[0];
  assert.equal((await call('POST', `/api/homes/${h.id}/report`, { token: asha.token, body: { reason: 'Fake photos' } })).status, 200);
  assert.equal((await call('GET', '/admin/api/reports', { token: boss })).body[0].reason, 'Fake photos');
  await call('POST', `/admin/api/homes/${h.id}`, { token: boss, body: { action: 'hide', reason: 'Fake photos' } });
  assert.equal((await call('GET', '/api/sync', { token: asha.token })).body.homes.length, 8);
  await call('PUT', '/admin/api/settings', { token: boss, body: { postDays: 14, freePlaces: 12, examples: false, signups: true, notice: 'Hi', supportPhone: '' } });
  const s = (await call('GET', '/api/sync', { token: ravi.token })).body;
  assert.deepEqual([s.left, s.config.postDays, s.config.notice, s.config.examples], [3, 14, 'Hi', false]);
  const np = (await call('POST', `/admin/api/users/${asha.user.id}`, { token: boss, body: { action: 'reset' } })).body.password;
  assert.equal((await call('GET', '/api/sync', { token: asha.token })).status, 401);
  assert.equal((await call('POST', '/api/login', { body: { mobile: '9876543210', password: np } })).status, 200);
  await call('POST', `/admin/api/users/${ravi.user.id}`, { token: boss, body: { action: 'block' } });
  assert.equal((await call('GET', '/api/sync', { token: ravi.token })).status, 401);
  assert.equal((await call('POST', '/api/login', { body: { mobile: '9876543211', password: 'secret12' } })).status, 403);
});

test('a new version is offered and downloads, whole or in part', async () => {
  assert.equal((await fetch(`${base}/download`)).status, 404);
  const apk = Buffer.concat([Buffer.from('504b0304', 'hex'), Buffer.alloc(2e5, 7)]);
  const up = (v, b, raw = apk) => call('POST', `/admin/api/releases?version=${v}&build=${b}&notes=New&required=1`, { token: boss, raw });
  assert.equal((await up('1.2.0', 4, Buffer.alloc(2e5))).status, 400);
  assert.equal((await up('1.2.0', 4)).status, 200);
  assert.equal((await up('1.2.0', 4)).status, 409);
  const c = (await call('GET', '/api/config')).body;
  assert.deepEqual([c.release.version, c.release.build, c.minBuild], ['1.2.0', 4, 4]);
  const d = await fetch(`${base}/download`);
  assert.match(d.headers.get('content-disposition'), /hyderabadi-rentals-1\.2\.0\.apk/);
  assert.equal((await d.arrayBuffer()).byteLength, apk.length);
  const part = await fetch(`${base}/download`, { headers: { range: 'bytes=100-199' } });
  assert.deepEqual([part.status, (await part.arrayBuffer()).byteLength], [206, 100]);
  assert.equal((await call('GET', '/admin/api/overview', { token: boss })).body.downloads, 1);
});

test('guessing passwords is slowed down', async () => {
  let last;
  for (let i = 0; i < 9; i++) last = await call('POST', '/api/login', { body: { mobile: '9111111111', password: `x${i}` }, ip: `10.0.0.${i}` });
  assert.equal(last.status, 429);
});

test('shops, extra answers and other cities', async () => {
  const k = await join1('Kiran', '9876543220'), p = [await photo(k.token)], more = { ready: 'Now', sqft: '400', road: 'Main road', junk: 'x' };
  const post = (b, build = 9) => call('POST', '/api/homes', { token: k.token, build, body: home(p, b) });
  const shop = { cat: 'shop', size: 'Ground floor', tenants: 'Anyone', unit: '', more };
  for (const bad of [{ ...shop, more: { ready: 'Now' } }, { ...shop, more: { ...more, sqft: '-4' } }, { ...shop, more: { ...more, washroom: 'Gold' } }, { ...shop, more: { ...more, suits: 'x'.repeat(81) } }, { cat: 'flat', more: {} }]) assert.equal((await post(bad)).status, 400, JSON.stringify(bad));
  const r = await post({ ...shop, area: 'Warangal', lat: 17.97, lng: 79.59 }), s = r.body.mine[0];
  assert.deepEqual([r.status, s.more, Math.round((s.endsAt - s.postedAt) / 86400e3)], [200, { sqft: '400', ready: 'Now', road: 'Main road' }, 14]);
  assert.equal((await call('GET', '/api/sync', { token: k.token, build: 9 })).body.homes.some((h) => h.cat === 'shop'), true);
  assert.equal((await call('GET', '/api/sync', { token: k.token, build: 8 })).body.homes.some((h) => h.cat === 'shop'), false);
  const f = (await post({ more: { ready: 'Now', bath: '2', parking: 'Car' } })).body.id;
  // An older app that edits keeps the extra answers.
  assert.equal((await call('PUT', `/api/homes/${f}`, { token: k.token, body: home(p, { rent: 19000 }) })).body.mine.find((h) => h.id === f).more.bath, '2');
  assert.equal((await call('GET', '/admin/api/homes?show=shops', { token: boss })).body.length, 1);
});

test('one phone, two accounts: posts are counted together, and a phone can be blocked', async () => {
  const dev = 'phone-code-0000000001', join2 = (name, mobile, d) => call('POST', '/api/signup', { dev: d, build: 9, body: { name, mobile, password: 'secret12' } });
  const a = (await join2('Meena', '9876543230', dev)).body, p = [await photo(a.token)], ids = [];
  for (let i = 0; i < 12; i++) ids.push((await call('POST', '/api/homes', { token: a.token, dev, body: home(p, { unit: `${i}` }) })).body.id);
  const b = (await join2('Meena two', '9876543231', dev)).body;
  assert.deepEqual([b.left, b.elsewhere, b.nextAt > Date.now()], [0, 12, true]);
  const pb = [await photo(b.token)];
  assert.equal((await call('POST', '/api/homes', { token: b.token, dev, body: home(pb) })).status, 409);
  await call('DELETE', `/api/homes/${ids[0]}`, { token: a.token, dev });
  assert.equal((await call('POST', '/api/homes', { token: b.token, dev, body: home(pb) })).status, 200);
  // Another phone is not affected.
  assert.equal((await join2('Far', '9876543232', 'phone-code-0000000002')).body.left, 12);
  const d = (await call('GET', `/admin/api/posters/${b.user.id}`, { token: boss })).body;
  assert.deepEqual([d.phones.length, d.phones[0].others[0].name], [1, 'Meena']);
  assert.equal(JSON.stringify(d).includes(dev), false);
  await call('POST', `/admin/api/users/${b.user.id}`, { token: boss, body: { action: 'block', phones: true } });
  assert.equal((await call('GET', '/api/sync', { token: a.token, dev })).status, 403);
  assert.equal((await join2('Third', '9876543233', dev)).status, 403);
  await call('POST', `/admin/api/users/${b.user.id}`, { token: boss, body: { action: 'unblock' } });
  assert.equal((await call('GET', '/api/sync', { token: a.token, dev })).status, 200);
});

test('a profile with a photo, and the team editing a post', async () => {
  const k = await join1('Lata', '9876543240'), pic = await photo(k.token), p = [await photo(k.token)], me = (body) => call('PATCH', '/api/me', { token: k.token, body });
  for (const bad of [{ email: 'lata' }, { photo: 'nope.jpg' }, { photo: (JSON.parse(db.prepare('SELECT data FROM homes').get().data)).photos[0] }, { role: 'King' }, { about: 'x'.repeat(201) }]) assert.equal((await me(bad)).status, 400, JSON.stringify(bad));
  const u = (await me({ name: 'Lata R', email: 'lata@example.com', photo: pic, role: 'Owner', about: 'Two flats' })).body.user;
  assert.deepEqual([u.name, u.photo, u.role], ['Lata R', pic, 'Owner']);
  const hid = (await call('POST', '/api/homes', { token: k.token, body: home(p) })).body.id;
  const other = await join1('Mani', '9876543241'), seen = (await call('GET', '/api/sync', { token: other.token })).body.homes.find((h) => h.id === hid);
  assert.deepEqual([seen.ownerPhoto, seen.ownerRole, seen.tick], [pic, 'Owner', false]);
  assert.equal(JSON.stringify(seen).includes('lata@'), false);
  assert.equal((await call('PUT', `/admin/api/homes/${hid}`, { token: k.token, body: { rent: 1000 } })).status, 401);
  assert.equal((await call('PUT', `/admin/api/homes/${hid}`, { token: boss, body: { rent: 'x' } })).status, 400);
  assert.equal((await call('PUT', `/admin/api/homes/${hid}`, { token: boss, body: { rent: 25000 } })).status, 200);
  assert.equal((await call('POST', `/admin/api/homes/${hid}/photo`, { token: boss, raw: JPG })).status, 200);
  const h = (await call('GET', '/api/sync', { token: k.token })).body.mine[0];
  assert.deepEqual([h.rent, h.photos.length, h.title], [25000, 2, 'Bright 2 BHK']);
  // The owner can still save the post with the added photo.
  assert.equal((await call('PUT', `/api/homes/${hid}`, { token: k.token, body: home(h.photos) })).status, 200);
  db.prepare('UPDATE photos SET at = 1 WHERE id = ?').run(pic);
  upkeep();
  assert.equal((await fetch(`${base}/photos/${pic}`)).status, 200);
});

test('the same place cannot be posted twice', async () => {
  const dev = 'phone-code-0000000009', k = await join1('Sana', '9876543250'), p = [await photo(k.token)];
  const post = (b) => call('POST', '/api/homes', { token: k.token, dev, body: home(p, b) }), ok = async (b) => { const r = await post(b); assert.equal(r.status, 200, JSON.stringify([b, r.body.error])); return r.body.id; };
  const pent = await ok({ cat: 'room', size: 'Penthouse room', unit: 'P1', floor: 5 });
  await ok({ unit: '101', floor: 2 });
  const f102 = await ok({ unit: '102', floor: 2 });
  const twin = await post({ unit: ' 1-01', floor: 2, title: 'Another title' });
  assert.deepEqual([twin.status, /already posted this place/.test(twin.body.error)], [409, true]);
  assert.equal((await post({ cat: 'room', size: '1 RK', unit: '101', floor: 2 })).status, 409);
  await ok({ unit: '101', floor: 2, building: 'Other Towers' });
  await ok({ unit: '101', floor: 2, lat: 17.46 });
  // Not by editing, nor from another account on the same phone.
  assert.equal((await call('PUT', `/api/homes/${f102}`, { token: k.token, dev, body: home(p, { unit: '101', floor: 2 }) })).status, 409);
  assert.equal((await call('PUT', `/api/homes/${f102}`, { token: k.token, dev, body: home(p, { unit: '102', floor: 2, rent: 9000 }) })).status, 200);
  const two = await join1('Sana two', '9876543251'), p2 = [await photo(two.token)];
  assert.equal((await call('POST', '/api/homes', { token: two.token, dev, body: home(p2, { unit: '101', floor: 2 }) })).status, 409);
  // Someone else, on another phone, may.
  assert.equal((await call('POST', '/api/homes', { token: two.token, body: home(p2, { unit: '101', floor: 2 }) })).status, 200);
  const hostel = { cat: 'hostel', size: 'Single', unit: '', floor: 0, building: 'Sri Sai', beds: 1 };
  await ok(hostel);
  assert.equal((await post(hostel)).status, 409);
  await call('DELETE', `/api/homes/${pent}`, { token: k.token });
  await ok({ cat: 'room', size: 'Penthouse room', unit: 'P1', floor: 5 });
});

test('a plan keeps posts up, gives the tick, and both end with it', async () => {
  const k = await join1('Omar', '9876543260'), other = await join1('Tara', '9876543261'), p = [await photo(k.token)], day = 86400e3;
  const id = (await call('POST', '/api/homes', { token: k.token, body: home(p) })).body.id, mine = async () => (await call('GET', '/api/sync', { token: k.token })).body, seen = async () => (await call('GET', '/api/sync', { token: other.token })).body.homes.find((h) => h.id === id);
  assert.deepEqual((await call('GET', '/api/config')).body.plans.map((x) => [x.title, x.price, x.was, x.posts]), [['Starter', 49, 199, 20], ['Plus', 99, 0, 50], ['Pro', 199, 0, 120], ['Max', 299, 0, 300]]);
  assert.equal((await call('POST', '/api/plan', { token: k.token, body: { plan: 'free-forever' } })).status, 400);
  await call('POST', '/api/plan', { token: k.token, body: { plan: 'm1' } });
  let r = (await call('POST', '/api/plan', { token: k.token, body: { plan: 'm1' } })).body;
  // Asking does not start anything.
  assert.deepEqual([r.user.asked, r.user.planEnds, (await seen()).tick], ['m1', 0, false]);
  assert.equal((await call('GET', '/admin/api/plans', { token: k.token })).status, 401);
  const asks = (await call('GET', '/admin/api/plans', { token: boss })).body.list.filter((x) => x.state === 'asked');
  assert.deepEqual(asks.map((x) => [x.name, x.price]), [['Omar', 49]]);
  assert.equal((await call('POST', `/admin/api/plans/${asks[0].id}`, { token: boss, body: { action: 'start' } })).status, 200);
  assert.equal((await call('POST', `/admin/api/plans/${asks[0].id}`, { token: boss, body: { action: 'start' } })).status, 404);
  r = await mine();
  assert.deepEqual([r.user.plan, r.user.asked, Math.round((r.user.planEnds - Date.now()) / day), r.mine[0].endsAt === r.user.planEnds, (await seen()).tick], ['m1', '', 30, true, true]);
  // A second plan follows the first, and new posts last as long.
  await call('POST', `/admin/api/users/${k.user.id}`, { token: boss, body: { action: 'plan', plan: 'm3' } });
  const later = (await call('POST', '/api/homes', { token: k.token, body: home(p, { unit: '7' }) })).body;
  assert.deepEqual([Math.round((later.mine[0].endsAt - Date.now()) / day), later.mine.length], [121, 2]);
  await call('POST', `/admin/api/users/${k.user.id}`, { token: boss, body: { action: 'unplan' } });
  r = await mine();
  assert.deepEqual([r.user.planEnds, Math.round((r.mine[0].endsAt - Date.now()) / day), (await seen()).tick], [0, 14, false]);
});

test('every type counts the same: one flat is one place, and so is one hostel room', async () => {
  const k = await join1('Hari', '9876543280'), p = [await photo(k.token)], rooms = (n, from = 1) => Array.from({ length: n }, (_, i) => ({ no: `${100 + from + i}`, size: 'Single', free: 1 }));
  const hostel = (n, building = 'Sri Sai') => home(p, { cat: 'hostel', size: 'Single', unit: '', floor: 0, building, rent: 7000, rooms: rooms(n) }), post = (b) => call('POST', '/api/homes', { token: k.token, body: b });
  const over = await post(hostel(13));
  assert.deepEqual([over.status, /12 places/.test(over.body.error)], [409, true]);
  const a = (await post(hostel(3))).body;
  assert.equal(a.left, 9);
  // The same number is used up by flats and by rooms, in any mix.
  for (let i = 0; i < 4; i++) assert.equal((await post(home(p, { unit: `f${i}` }))).body.left, 8 - i);
  assert.equal((await post(hostel(6, 'Second'))).status, 409);
  const full = (await post(hostel(5, 'Second'))).body;
  assert.deepEqual([full.left, full.nextAt > Date.now()], [0, true]);
  assert.match((await post(home(p, { unit: 'f9' }))).body.error, /All are used/);
  assert.equal((await call('POST', `/api/homes/${a.id}/rooms`, { token: k.token, body: { rooms: rooms(4) } })).status, 409);
  assert.equal((await call('PUT', `/api/homes/${a.id}`, { token: k.token, body: hostel(4) })).status, 409);
  // A bed that is taken, or fewer rooms, is always fine.
  assert.equal((await call('POST', `/api/homes/${a.id}/rooms`, { token: k.token, body: { rooms: rooms(3).map((r) => ({ ...r, free: 0 })) } })).status, 200);
  await call('POST', `/admin/api/users/${k.user.id}`, { token: boss, body: { action: 'plan', plan: 'm1' } });
  const g = (await call('PUT', `/api/homes/${a.id}`, { token: k.token, body: hostel(10) })).body;
  assert.deepEqual([g.left, g.limits], [1, { posts: 20, rooms: 20 }]);
});

test('the team changes prices; a request keeps the price it was made with', async () => {
  const k = await join1('Gita', '9876543290'), now = (await call('GET', '/admin/api/plans', { token: boss })).body.plans, edit = Object.fromEntries(now.map((p) => [p.id, { price: p.price, was: p.was, posts: p.posts, rooms: p.rooms }]));
  await call('POST', '/api/plan', { token: k.token, body: { plan: 'm1' } });
  assert.equal((await call('PUT', '/admin/api/plans', { token: k.token, body: edit })).status, 401);
  assert.equal((await call('PUT', '/admin/api/plans', { token: boss, body: { ...edit, m1: { ...edit.m1, price: 0 } } })).status, 400);
  assert.equal((await call('PUT', '/admin/api/plans', { token: boss, body: { ...edit, m1: { ...edit.m1, price: 149 } } })).body[0].price, 149);
  assert.equal((await call('GET', '/api/config')).body.plans[0].price, 149);
  assert.equal((await call('GET', '/admin/api/plans', { token: boss })).body.list.find((x) => x.name === 'Gita').price, 49);
  await call('PUT', '/admin/api/plans', { token: boss, body: edit });
});

test('owners see visitors, and numbers only of people who allow it', async () => {
  const k = await join1('Uma', '9876543270'), a = await join1('Quiet', '9876543271'), b = await join1('Caller', '9876543272'), c = await join1('Open', '9876543273'), p = [await photo(k.token)];
  const id = (await call('POST', '/api/homes', { token: k.token, body: home(p) })).body.id, visit = (who, kind) => call('POST', `/api/homes/${id}/visit`, { token: who.token, body: { kind } });
  await call('PATCH', '/api/me', { token: c.token, body: { open: true } });
  for (const [w, x] of [[a, 'view'], [a, 'view'], [b, 'view'], [b, 'callme'], [c, 'view']]) await visit(w, x);
  assert.equal((await call('GET', `/api/homes/${id}/visitors`, { token: a.token })).status, 404);
  const v = (await call('GET', `/api/homes/${id}/visitors`, { token: k.token })).body;
  assert.deepEqual([v.views, v.calls, v.hidden, v.people.map((x) => x.name).sort()], [3, 1, 1, ['Caller', 'Open']]);
  assert.equal(JSON.stringify(v).includes('9876543271') || JSON.stringify(v).includes('Quiet'), false);
  const m = (await call('GET', '/api/sync', { token: k.token })).body.mine[0];
  assert.deepEqual([m.views, m.calls], [3, 1]);
});

test('online payment: only money that really came in starts a plan', async () => {
  const k = await join1('Payal', '9876543300'), hmac = (s, t) => createHmac('sha256', s).update(t).digest('hex'), pass = 'long-enough-1';
  const buy = (plan = 'm3') => call('POST', '/api/pay', { token: k.token, body: { plan } }), state = async (id) => (await call('GET', `/api/pay/${id}`, { token: k.token })).body, plan = async () => (await call('GET', '/api/sync', { token: k.token })).body.user;
  const keys = { gate: 'razorpay', keyId: 'rzp_live_abc123', secret: 'right-secret-1', hook: 'hook-secret-1', password: pass };
  assert.equal((await buy()).status, 409);
  // Setting the keys needs the password, right keys, and never gives the secret back.
  for (const bad of [{ ...keys, password: 'x' }, { ...keys, secret: 'wrong-secret-1' }, { ...keys, keyId: 'abcdefg' }, { ...keys, gate: 'nobody' }, { gate: 'razorpay', keyId: 'rzp_test_abc123', secret: 'test-secret-11', password: pass }]) assert.equal((await call('PUT', '/admin/api/pay', { token: boss, body: bad })).status, 400);
  assert.equal((await call('PUT', '/admin/api/pay', { token: k.token, body: keys })).status, 401);
  assert.equal((await call('PUT', '/admin/api/pay', { token: boss, body: keys })).status, 200);
  const shown = await call('GET', '/admin/api/pay', { token: boss });
  assert.deepEqual([shown.body.mode, shown.body.gate, shown.body.keyId, shown.body.hasHook, JSON.stringify(shown.body).includes('right-secret')], ['live', 'razorpay', 'rzp_live_abc123', true, false]);
  assert.doesNotMatch(readFileSync(join(DATA, 'rentals.db')).toString('latin1'), /right-secret/);

  const a = (await buy()).body, page = await fetch(base + a.path);
  assert.deepEqual([page.status, /razorpay\.com/.test(page.headers.get('content-security-policy'))], [200, true]);
  assert.doesNotMatch((await fetch(`${base}/admin`)).headers.get('content-security-policy'), /razorpay/);
  const c = (await call('GET', `/api/checkout/${a.id}`)).body, rz = c.order;
  assert.deepEqual([c.price, c.key, JSON.stringify(c).includes('secret')], [99, 'rzp_live_abc123', false]);
  assert.equal((await call('GET', `/api/pay/${a.id}`, { token: ravi.token })).status, 401); // ravi is blocked
  await call('POST', `/api/checkout/${a.id}/event`, { body: { what: 'open' } });
  await call('POST', `/api/checkout/${a.id}/event`, { body: { what: 'closed' } });
  assert.equal((await state(a.id)).state, 'closed');
  // Nobody can say they paid: without money, with too little, or with another order's payment.
  assert.equal((await call('POST', `/api/checkout/${a.id}/event`, { body: { what: 'paid' } })).status, 400);
  const done = (id) => call('POST', `/api/checkout/${id}/done`, { body: {} });
  assert.notEqual((await done(a.id, rz, 'pay_1')).body.state, 'paid');
  const money = (id, order, more = {}) => ({ id, order_id: order, amount: 9900, currency: 'INR', status: 'captured', method: 'upi', ...more });
  for (const wrong of [{ amount: 100 }, { currency: 'USD' }, { status: 'failed' }, { order_id: 'order_other' }]) {
    bank.paid[rz] = [money('pay_1', rz, wrong)];
    assert.notEqual((await done(a.id, rz, 'pay_1')).body.state, 'paid', JSON.stringify(wrong));
  }
  assert.equal((await plan()).planEnds, 0);
  // Held money is taken, then the plan starts once, however many answers come at the same time.
  bank.paid[rz] = [money('pay_0', rz, { status: 'failed' }), money('pay_1', rz, { status: 'authorized' })];
  const hook = (event, payment, more = {}) => { const raw = JSON.stringify({ event, payload: { payment: { entity: payment }, ...more } }); return call('POST', '/api/gateway/razorpay', { raw, sign: hmac('hook-secret-1', raw) }); };
  assert.equal((await call('POST', '/api/gateway/razorpay', { raw: '{}', sign: 'f'.repeat(64) })).status, 400);
  assert.equal((await call('POST', '/api/gateway/cashfree', { raw: '{}' })).status, 400);
  const all = await Promise.all([done(a.id, rz, 'pay_1'), hook('payment.captured', { id: 'pay_1', order_id: rz }), hook('order.paid', { id: 'pay_1', order_id: rz }), done(a.id, rz, 'pay_1')]);
  assert.ok(all.every((r) => r.status === 200), JSON.stringify(all));
  const u = await plan();
  assert.deepEqual([u.plan, Math.round((u.planEnds - Date.now()) / 86400e3), bank.captures >= 1, (await state(a.id)).state], ['m3', 91, true, 'paid']);
  // A late "failed" or "closed" changes nothing.
  await hook('payment.failed', { id: 'pay_0', order_id: rz });
  await call('POST', `/api/checkout/${a.id}/event`, { body: { what: 'closed' } });
  assert.equal((await state(a.id)).state, 'paid');

  // The answer never came, but the money did: found later without the app.
  const b = (await buy('m1')).body, rzb = (await call('GET', `/api/checkout/${b.id}`)).body.order;
  bank.paid[rzb] = [money('pay_2', rzb, { amount: 4900, method: 'card' })];
  await catchUp();
  assert.equal((await call('GET', `/api/checkout/${b.id}`)).body.state, 'paid');
  assert.deepEqual([(await state(b.id)).state, Math.round(((await plan()).planEnds - Date.now()) / 86400e3)], ['paid', 121]);
  const m = (await call('GET', '/admin/api/money?days=30', { token: boss })).body;
  assert.deepEqual([m.payers[0].name, m.payers[0].sum, m.states.paid], ['Payal', 148, 2]);
  assert.equal(m.days.reduce((n, d) => n + d.sum, 0), m.sum);
  assert.equal(m.orders[0].payment, 'pay_2');
  assert.deepEqual((await call('GET', `/admin/api/orders/${a.id}`, { token: boss })).body.events.map((e) => e.what), ['started', 'open', 'closed', 'paid']);
  // Money back ends that plan and leaves the other one.
  await hook('refund.processed', { id: 'pay_2', order_id: rzb, amount_refunded: 4900 });
  assert.deepEqual([(await state(b.id)).state, Math.round(((await plan()).planEnds - Date.now()) / 86400e3)], ['refunded', 91]);
  assert.equal((await call('GET', '/admin/api/money', { token: boss })).body.payers.find((p) => p.name === 'Payal').sum, 99);
  const h = (await call('GET', '/api/payments', { token: k.token })).body;
  assert.deepEqual(h.orders.map((o) => o.state), ['refunded', 'paid']);
  assert.equal(JSON.stringify(h).includes('pay_'), false);

  // Razorpay is down: nothing breaks and nothing is charged.
  bank.down = true;
  assert.equal((await buy()).status, 502);
  bank.down = false;
  // Test keys work only for the tester, and count as no money.
  await call('PUT', '/admin/api/pay', { token: boss, body: { gate: 'razorpay', keyId: 'rzp_test_abc123', secret: 'test-secret-11', tester: '9876543301', password: pass } });
  assert.equal((await buy()).status, 409);
  const t = await join1('Tester', '9876543301'), o = (await call('POST', '/api/pay', { token: t.token, body: { plan: 'y1' } })).body, rzt = (await call('GET', `/api/checkout/${o.id}`)).body.order;
  bank.paid[rzt] = [money('pay_3', rzt, { amount: 29900 })];
  await catchUp();
  assert.ok((await call('GET', '/api/sync', { token: t.token })).body.user.planEnds > Date.now());
  assert.equal((await call('GET', '/admin/api/money', { token: boss })).body.payers.some((p) => p.name === 'Tester'), false);
  await call('PUT', '/admin/api/pay', { token: boss, body: { off: true, password: pass } });
  assert.deepEqual([existsSync(join(DATA, 'pay.json')), (await buy()).status], [false, 409]);
});

test('another payment company works the same way', async () => {
  const k = await join1('Cash', '9876543320'), pass = 'long-enough-1', keys = { gate: 'cashfree', mode: 'live', keyId: 'app-id-1', secret: 'cash-secret-1', password: pass };
  assert.equal((await call('PUT', '/admin/api/pay', { token: boss, body: { ...keys, secret: 'cash-secret-2' } })).status, 400);
  assert.equal((await call('PUT', '/admin/api/pay', { token: boss, body: keys })).status, 200);
  const a = (await call('POST', '/api/pay', { token: k.token, body: { plan: 'm3' } })).body, c = (await call('GET', `/api/checkout/${a.id}`)).body;
  assert.deepEqual([c.gate, c.session, c.mode, JSON.stringify(c).includes('secret')], ['cashfree', 'session_1', 'production', false]);
  assert.deepEqual([free.orders[a.id].order_amount, free.orders[a.id].customer_details.customer_phone], [99, '9876543320']);
  const event = (type, secret = 'cash-secret-1') => { const raw = JSON.stringify({ type, data: { order: { order_id: a.id }, payment: { payment_message: 'Bank said no' } } }), t = '1700000000'; return call('POST', '/api/gateway/cashfree', { raw, head: { 'x-webhook-timestamp': t, 'x-webhook-signature': createHmac('sha256', secret).update(t + raw).digest('base64') } }); }, state = async () => (await call('GET', `/api/checkout/${a.id}`)).body.state;
  assert.equal((await event('PAYMENT_SUCCESS_WEBHOOK', 'wrong')).status, 400);
  assert.equal((await event('PAYMENT_FAILED_WEBHOOK')).status, 200);
  assert.equal(await state(), 'failed');
  // A signed "success" still needs the money to be there.
  free.paid[a.id] = [{ cf_payment_id: 5, order_id: a.id, payment_status: 'SUCCESS', payment_amount: 1, payment_currency: 'INR', payment_group: 'upi' }];
  await event('PAYMENT_SUCCESS_WEBHOOK');
  assert.equal(await state(), 'failed');
  free.paid[a.id][0].payment_amount = 99;
  await event('PAYMENT_SUCCESS_WEBHOOK');
  assert.equal(await state(), 'paid');
  assert.ok((await call('GET', '/api/sync', { token: k.token })).body.user.planEnds > Date.now());
  // Sent back by hand in the company's dashboard, then marked by the team.
  assert.equal((await call('POST', `/admin/api/orders/${a.id}`, { token: k.token, body: { action: 'refunded' } })).status, 401);
  await call('POST', `/admin/api/orders/${a.id}`, { token: boss, body: { action: 'refunded' } });
  assert.deepEqual([(await call('GET', '/api/sync', { token: k.token })).body.user.planEnds, await state()], [0, 'refunded']);
  await call('PUT', '/admin/api/pay', { token: boss, body: { off: true, password: pass } });
});

test('banners and ads show in their time, and count', async () => {
  const k = await join1('Bala', '9876543310'), photo1 = (await call('POST', '/admin/api/photos', { token: boss, raw: JPG })).body.id, mine = await photo(k.token);
  const b = { kind: 'ad', place: 'home', title: 'Fresh tiffins daily', button: 'Order', photo: photo1, link: 'https://example.com/a', look: 'gold', running: true, starts: 0, ends: null, sort: 1 }, seen = async () => (await call('GET', '/api/config')).body.banners.map((x) => x.title);
  for (const bad of [{ link: 'javascript:alert(1)' }, { link: 'http://x.com' }, { photo: mine }, { look: 'blue' }, { title: 'x' }, { starts: 5, ends: 4 }, { link: 'cat:castle' }]) assert.equal((await call('POST', '/admin/api/banners', { token: boss, body: { ...b, ...bad } })).status, 400, JSON.stringify(bad));
  assert.equal((await call('POST', '/admin/api/banners', { token: k.token, body: b })).status, 401);
  await call('POST', '/admin/api/banners', { token: boss, body: b });
  await call('POST', '/admin/api/banners', { token: boss, body: { ...b, title: 'Next week', starts: Date.now() + 7 * 86400e3 } });
  await call('POST', '/admin/api/banners', { token: boss, body: { ...b, title: 'Over', ends: 5 } });
  assert.deepEqual(await seen(), ['Fresh tiffins daily']);
  const l = (await call('GET', '/admin/api/banners', { token: boss })).body, one = l.find((x) => x.title === b.title);
  for (const kind of ['view', 'view', 'click']) await call('POST', `/api/banners/${one.id}/hit`, { token: k.token, body: { kind } });
  await call('PUT', `/admin/api/banners/${one.id}`, { token: boss, body: { running: false } });
  assert.deepEqual(await seen(), []);
  const now = (await call('GET', '/admin/api/banners', { token: boss })).body.find((x) => x.id === one.id);
  assert.deepEqual([now.views, now.clicks, now.running], [2, 1, 0]);
  db.prepare('UPDATE photos SET at = 1 WHERE id = ?').run(photo1);
  upkeep();
  assert.equal((await fetch(`${base}/photos/${photo1}`)).status, 200);
  await call('DELETE', `/admin/api/banners/${one.id}`, { token: boss });
  assert.equal((await call('GET', '/admin/api/banners', { token: boss })).body.length, 2);
});

test('upkeep clears unused photos, keeps used ones and makes a backup', () => {
  writeFileSync(join(DATA, 'photos', 'old.jpg'), JPG);
  db.prepare('INSERT INTO photos VALUES (?, ?, ?)').run('old.jpg', 'x', 1);
  db.prepare('UPDATE photos SET at = 1').run();
  upkeep();
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM photos WHERE id = 'old.jpg'").get().n, 0);
  assert.ok(db.prepare('SELECT COUNT(*) AS n FROM photos').get().n >= 2);
  assert.ok(readFileSync(join(DATA, 'backups', `${new Date().toISOString().slice(0, 10)}.db`)).length > 1000);
});
