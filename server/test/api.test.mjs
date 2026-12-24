import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';

process.env.DATA_DIR = mkdtempSync(join(tmpdir(), 'rentals-'));
const { server, db, DATA, upkeep } = await import('../server.mjs');
let base;
before(() => new Promise((ok) => server.listen(0, () => ((base = `http://127.0.0.1:${server.address().port}`), ok()))));
after(() => { server.close(); server.closeAllConnections(); db.close(); });

const call = async (method, path, { token, body, raw, ip } = {}) => {
  const r = await fetch(base + path, { method, headers: { ...(token ? { authorization: `Bearer ${token}` } : {}), ...(ip ? { 'x-forwarded-for': ip } : {}) }, body: raw ?? (body ? JSON.stringify(body) : undefined) });
  return { status: r.status, body: await r.json() };
};
const JPG = Buffer.concat([Buffer.from('ffd8ffe000104a464946', 'hex'), Buffer.alloc(400)]);
const home = (photos, more = {}) => ({ cat: 'flat', title: 'Bright 2 BHK', about: '', rent: 20000, deposit: 40000, maintenance: 0, size: '2 BHK', furnishing: 'Semi', tenants: 'Family', amenities: ['Lift'], photos, area: 'Madhapur', address: 'Behind the park', lat: 17.449, lng: 78.391, phone: '9876543210', building: 'Lake View', unit: '302', showUnit: false, floor: 3, floors: 5, ...more });
const join1 = async (name, mobile) => (await call('POST', '/api/signup', { body: { name, mobile, password: 'secret12' } })).body;
const photo = async (token) => (await call('POST', '/api/photos', { token, raw: JPG })).body.id;
let asha, ravi, boss, first;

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
  assert.equal(r.body.left, 9);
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

test('ten posts in seven days, even at the same moment or after deleting', async () => {
  const p = [await photo(ravi.token)];
  const got = await Promise.all(Array.from({ length: 14 }, () => call('POST', '/api/homes', { token: ravi.token, body: home(p) })));
  assert.equal(got.filter((r) => r.status === 200).length, 10);
  await call('DELETE', `/api/homes/${got.find((r) => r.status === 200).body.id}`, { token: ravi.token });
  assert.equal((await call('POST', '/api/homes', { token: ravi.token, body: home(p) })).status, 409);
  assert.ok((await call('GET', '/api/sync', { token: ravi.token })).body.nextAt > Date.now());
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
  await call('PUT', '/admin/api/settings', { token: boss, body: { postDays: 14, maxPosts: 12, examples: false, signups: true, notice: 'Hi', supportPhone: '' } });
  const s = (await call('GET', '/api/sync', { token: ravi.token })).body;
  assert.deepEqual([s.left, s.config.postDays, s.config.notice, s.config.examples], [2, 14, 'Hi', false]);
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

test('upkeep clears unused photos, keeps used ones and makes a backup', () => {
  writeFileSync(join(DATA, 'photos', 'old.jpg'), JPG);
  db.prepare('INSERT INTO photos VALUES (?, ?, ?)').run('old.jpg', 'x', 1);
  db.prepare('UPDATE photos SET at = 1').run();
  upkeep();
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM photos WHERE id = 'old.jpg'").get().n, 0);
  assert.ok(db.prepare('SELECT COUNT(*) AS n FROM photos').get().n >= 2);
  assert.ok(readFileSync(join(DATA, 'backups', `${new Date().toISOString().slice(0, 10)}.db`)).length > 1000);
});
