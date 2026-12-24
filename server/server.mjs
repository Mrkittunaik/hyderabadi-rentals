// Hyderabadi Rentals server: app API, admin API, download page. Node only, no packages.
import { createHash, randomBytes, scrypt as _scrypt, timingSafeEqual } from 'node:crypto';
import { createReadStream, createWriteStream, existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { dirname, extname, join, normalize } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { GATES, keyStore, PayError } from './gateways/index.mjs';

const scrypt = promisify(_scrypt);
const HERE = dirname(fileURLToPath(import.meta.url));
const DATA = process.env.DATA_DIR || join(HERE, 'data');
const DAY = 86400e3;
for (const d of ['photos', 'apk', 'backups']) mkdirSync(join(DATA, d), { recursive: true });

// ---- database ----

const db = new DatabaseSync(join(DATA, 'rentals.db'));
db.exec(`
PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 4000;
CREATE TABLE IF NOT EXISTS users(id TEXT PRIMARY KEY, name TEXT NOT NULL, mobile TEXT NOT NULL UNIQUE, pass TEXT NOT NULL, blocked INTEGER NOT NULL DEFAULT 0, created INTEGER NOT NULL, seen INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS admins(id TEXT PRIMARY KEY, name TEXT NOT NULL UNIQUE, pass TEXT NOT NULL, created INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS sessions(hash TEXT PRIMARY KEY, kind TEXT NOT NULL, owner TEXT NOT NULL, seen INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS homes(id TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE, data TEXT NOT NULL, posted INTEGER NOT NULL, ends INTEGER NOT NULL, rented INTEGER NOT NULL DEFAULT 0, hidden TEXT, deleted INTEGER);
CREATE INDEX IF NOT EXISTS homes_ends ON homes(ends);
CREATE INDEX IF NOT EXISTS homes_owner ON homes(owner);
CREATE TABLE IF NOT EXISTS publishes(user TEXT NOT NULL, at INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS publishes_user ON publishes(user, at);
CREATE TABLE IF NOT EXISTS photos(id TEXT PRIMARY KEY, user TEXT NOT NULL, at INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS reports(id INTEGER PRIMARY KEY, home TEXT NOT NULL, user TEXT NOT NULL, reason TEXT NOT NULL, at INTEGER NOT NULL, done INTEGER NOT NULL DEFAULT 0, UNIQUE(home, user));
-- Who opened a home, and who called or wrote about it. One line for each person and home.
CREATE TABLE IF NOT EXISTS visits(home TEXT NOT NULL, user TEXT NOT NULL, kind TEXT NOT NULL, n INTEGER NOT NULL, at INTEGER NOT NULL, PRIMARY KEY(home, user, kind)) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS releases(build INTEGER PRIMARY KEY, version TEXT NOT NULL, notes TEXT NOT NULL, required INTEGER NOT NULL, size INTEGER NOT NULL, sha TEXT NOT NULL, at INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS settings(k TEXT PRIMARY KEY, v TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS activity(id INTEGER PRIMARY KEY, admin TEXT NOT NULL, what TEXT NOT NULL, at INTEGER NOT NULL);
-- Which accounts were used on which phone. The phone sends a scrambled code, not its real number.
CREATE TABLE IF NOT EXISTS devices(id TEXT NOT NULL, user TEXT NOT NULL, first INTEGER NOT NULL, last INTEGER NOT NULL, PRIMARY KEY(id, user)) WITHOUT ROWID;
-- Every plan somebody asked for or got. state: asked, on or no.
CREATE TABLE IF NOT EXISTS plans(id INTEGER PRIMARY KEY, user TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE, plan TEXT NOT NULL, price INTEGER NOT NULL, state TEXT NOT NULL, at INTEGER NOT NULL, starts INTEGER, ends INTEGER, days INTEGER NOT NULL, posts INTEGER NOT NULL, rooms INTEGER NOT NULL,
  -- source: online, manual, gift or test. on_at: when it was turned on, which is when the money counts.
  source TEXT NOT NULL DEFAULT 'manual', ord TEXT, on_at INTEGER);
-- Every online payment that was started. state: new, open, closed, failed, paid or refunded.
CREATE TABLE IF NOT EXISTS orders(id TEXT PRIMARY KEY, user TEXT NOT NULL, plan TEXT NOT NULL, price INTEGER NOT NULL, days INTEGER NOT NULL, posts INTEGER NOT NULL, rooms INTEGER NOT NULL, test INTEGER NOT NULL, gate TEXT NOT NULL, ref TEXT, session TEXT, payment TEXT, method TEXT, state TEXT NOT NULL, note TEXT, refunded INTEGER NOT NULL DEFAULT 0, tries INTEGER NOT NULL DEFAULT 0, at INTEGER NOT NULL, done INTEGER);
CREATE UNIQUE INDEX IF NOT EXISTS orders_ref ON orders(gate, ref);
CREATE INDEX IF NOT EXISTS orders_user ON orders(user, at);
CREATE TABLE IF NOT EXISTS order_events(id INTEGER PRIMARY KEY, ord TEXT NOT NULL, what TEXT NOT NULL, note TEXT, at INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS order_events_ord ON order_events(ord);
-- Pictures at the top of Home and between the homes in Explore. An ad says that it is one.
CREATE TABLE IF NOT EXISTS banners(id INTEGER PRIMARY KEY, kind TEXT NOT NULL, place TEXT NOT NULL, title TEXT NOT NULL, button TEXT NOT NULL, photo TEXT NOT NULL, link TEXT NOT NULL, look TEXT NOT NULL, running INTEGER NOT NULL, starts INTEGER NOT NULL, ends INTEGER, sort INTEGER NOT NULL, views INTEGER NOT NULL DEFAULT 0, clicks INTEGER NOT NULL DEFAULT 0);
CREATE TABLE IF NOT EXISTS blocked_devices(id TEXT PRIMARY KEY, user TEXT NOT NULL, at INTEGER NOT NULL);
`);
/** Adds columns that older databases do not have yet. */
for (const [t, c, def] of [['users', 'profile', "TEXT NOT NULL DEFAULT '{}'"], ['users', 'plan_ends', 'INTEGER NOT NULL DEFAULT 0'], ['publishes', 'device', "TEXT NOT NULL DEFAULT ''"], ['publishes', 'home', 'TEXT']])
  if (!db.prepare(`SELECT 1 FROM pragma_table_info('${t}') WHERE name = ?`).get(c)) db.exec(`ALTER TABLE ${t} ADD COLUMN ${c} ${def}`);
db.exec('CREATE INDEX IF NOT EXISTS publishes_device ON publishes(device)');
const cache = new Map();
const q = (sql) => cache.get(sql) ?? (cache.set(sql, db.prepare(sql)), cache.get(sql));
const one = (sql, ...a) => q(sql).get(...a);
const all = (sql, ...a) => q(sql).all(...a);
const run = (sql, ...a) => q(sql).run(...a);
function tx(f) {
  db.exec('BEGIN IMMEDIATE');
  try { const r = f(); db.exec('COMMIT'); return r; } catch (e) { db.exec('ROLLBACK'); throw e; }
}

/** With a plan, posts stay up until it ends, more can be posted, and the owner has a blue tick. Prices in rupees; the dashboard can change them. [was] is the regular price during an offer. */
const PLANS = [
  { id: 'm1', title: 'Starter', name: '1 month', days: 30, price: 49, was: 199, posts: 10, rooms: 20 }, { id: 'm3', title: 'Plus', name: '3 months', days: 91, price: 99, was: 0, posts: 20, rooms: 50 },
  { id: 'm6', title: 'Pro', name: '6 months', days: 182, price: 199, was: 0, posts: 40, rooms: 120 }, { id: 'y1', title: 'Max', name: '1 year', days: 365, price: 299, was: 0, posts: 100, rooms: 300 },
];
const plansNow = () => { const own = settings().planEdits; return PLANS.map((p) => ({ ...p, ...own[p.id] })); };
const DEFAULTS = { payLink: '', planEdits: {}, freePosts: 3, freeRooms: 5, upi: '', upiName: '', postDays: 7, examples: true, signups: true, notice: '', supportPhone: '' };
const settings = () => ({ ...DEFAULTS, ...Object.fromEntries(all('SELECT k, v FROM settings').filter((r) => r.k in DEFAULTS).map((r) => [r.k, JSON.parse(r.v)])) });
const count = (k) => Number(one('SELECT v FROM settings WHERE k = ?', k)?.v ?? 0);
const bump = (k) => run('INSERT INTO settings VALUES (?, ?) ON CONFLICT(k) DO UPDATE SET v = CAST(v AS INTEGER) + 1', k, '1');

// The first admin is made with this one-time code, readable only on the server.
const CODE = join(DATA, 'setup-code.txt');
if (!one('SELECT id FROM admins LIMIT 1') && !existsSync(CODE)) writeFileSync(CODE, randomBytes(9).toString('base64url') + '\n', { mode: 0o600 });

// ---- helpers ----

class Bad extends Error { constructor(status, message, extra) { super(message); this.status = status; this.extra = extra; } }
const id = () => randomBytes(9).toString('base64url');
const sha = (s) => createHash('sha256').update(s).digest('hex');
async function hashPass(p) { const salt = randomBytes(16); return `${salt.toString('hex')}:${(await scrypt(p, salt, 32)).toString('hex')}`; }
async function checkPass(p, stored) {
  const [salt, want] = (stored ?? `${'0'.repeat(32)}:${'0'.repeat(64)}`).split(':');
  const got = await scrypt(p, Buffer.from(salt, 'hex'), 32);
  return timingSafeEqual(got, Buffer.from(want, 'hex')) && !!stored;
}
function newSession(kind, owner) {
  const token = randomBytes(32).toString('base64url');
  run('INSERT INTO sessions VALUES (?, ?, ?, ?)', sha(token), kind, owner, Date.now());
  return token;
}

const hits = new Map();
/** At most [n] in [ms] for one key. */
function limit(key, n, ms) {
  const t = Date.now(), l = (hits.get(key) ?? []).filter((x) => t - x < ms);
  if (l.length >= n) throw new Bad(429, 'Too many tries. Wait a little and try again.');
  l.push(t);
  hits.set(key, l);
}

/** The web server in front adds the caller's address last. */
const ipOf = (req) => (req.headers['x-forwarded-for'] ?? '').split(',').pop().trim() || req.socket.remoteAddress || '?';

function read(req, max) {
  return new Promise((ok, no) => {
    const parts = [];
    let n = 0;
    if (Number(req.headers['content-length'] ?? 0) > max) return no(new Bad(413, 'That file is too big.'));
    req.on('data', (d) => ((n += d.length) > max ? (no(new Bad(413, 'That file is too big.')), req.destroy()) : parts.push(d)));
    req.on('end', () => ok(Buffer.concat(parts)));
    req.on('error', no);
  });
}
async function body(req) {
  const b = await read(req, 64e3);
  let j;
  try { j = JSON.parse(b.toString() || '{}'); } catch { throw new Bad(400, 'Bad request.'); }
  if (!j || typeof j !== 'object' || Array.isArray(j)) throw new Bad(400, 'Bad request.');
  return j;
}
const text = (v, name, min, max) => {
  const s = typeof v === 'string' ? v.trim() : '';
  if (s.length < min) throw new Bad(400, `${name} is too short.`);
  if (s.length > max) throw new Bad(400, `${name} is too long.`);
  return s;
};
const whole = (v, name, min, max) => {
  if (!Number.isInteger(v) || v < min || v > max) throw new Bad(400, `${name} is not right.`);
  return v;
};
const pick = (v, name, list) => {
  if (!list.includes(v)) throw new Bad(400, `${name} is not right.`);
  return v;
};
const mobileOf = (v) => {
  if (!/^[6-9]\d{9}$/.test(v ?? '')) throw new Bad(400, 'Enter a 10-digit mobile number that starts with 6, 7, 8 or 9.');
  return v;
};
const passOf = (v) => {
  if (typeof v !== 'string' || v.length < 6 || v.length > 100) throw new Bad(400, 'Use a password with 6 or more characters.');
  return v;
};

// ---- homes ----

const BHK = ['1 BHK', '2 BHK', '3 BHK', '4+ BHK'], SHARE = ['Single', '2 sharing', '3 sharing', '4+ sharing'];
const SIZES = { hostel: SHARE, room: ['Single room', '1 RK', 'Shared room', 'Penthouse room'], flat: BHK, house: BHK, villa: BHK, coliving: SHARE, guest: ['Single room', 'Double room', 'Family room', 'Whole place'] };
/** Places for a business. Apps before build 9 do not know them. */
const SHOPS = {
  shop: ['Ground floor', 'Upper floor', 'Basement', 'Small stall'], showroom: ['Ground floor', 'Two floors', 'Upper floor', 'Whole building'], office: ['Private office', 'Shared desks', 'Whole floor', 'Whole building'],
  mall: ['Shop unit', 'Kiosk', 'Food court', 'Large store'], godown: ['Warehouse', 'Store room', 'Cold storage', 'Open yard'], eatery: ['Cafe', 'Restaurant', 'Cloud kitchen', 'Small stall'],
};
Object.assign(SIZES, SHOPS);
/** The extra answers, as in lib/fields.dart: choices, or the most digits, or 0 for words. */
const YES = ['Yes', 'No'];
const MORE = {
  bath: ['1', '2', '3', '4+'], bathKind: ['Attached', 'Shared'], balcony: ['None', '1', '2', '3+'], sqft: 6, plot: 5, parking: ['None', 'Bike', 'Car', 'Bike and car'], water: ['City water', 'Borewell', 'Both'], facing: ['East', 'West', 'North', 'South'],
  age: ['New', 'Under 5 years', '5 to 10 years', 'Over 10 years'], ready: ['Now', 'In 15 days', 'In a month'], stay: ['Any', '3 months', '6 months', '11 months'], lease: ['11 months', '1 year', '3 years', '5 years'], notice: ['None', '15 days', '1 month', '2 months'],
  diet: ['Anything', 'Only veg'], bargain: YES, by: ['Owner', 'Agent', 'Caretaker'], meals: ['Included', 'Extra cost', 'Not given'], bill: ['Included', 'Extra'], gate: ['Never', '9 pm', '10 pm', '11 pm'], visitors: ['Allowed', 'Daytime only', 'Not allowed'],
  road: ['Main road', 'Inside lane', 'Inside a building'], washroom: ['Own', 'Shared', 'None'], power: 4, front: 4, height: 3, seats: 4, suits: 0, kitchen: ['Own', 'Shared', 'None'], guests: ['1', '2', '3', '4', '5 or more'], cancel: ['Full refund', 'Part refund', 'No refund'],
  cabins: 3, hours: ['Any time', 'Office hours'], truck: ['Truck', 'Small van', 'Bike only'], dock: YES, cooking: ['Ready to use', 'Empty'], gas: YES, exhaust: YES,
};
const HOME = ['ready', 'bath', 'parking'], SHOP = ['ready', 'sqft', 'road'];
const NEED = { flat: HOME, house: HOME, villa: HOME, room: ['ready', 'bathKind'], hostel: ['meals', 'bill', 'bathKind'], coliving: ['meals', 'bill', 'bathKind'], guest: ['guests', 'bathKind'], shop: SHOP, showroom: SHOP, office: SHOP, mall: ['ready', 'sqft'], godown: [...SHOP, 'truck'], eatery: [...SHOP, 'cooking'] };
function moreOf(j, cat) {
  // Older apps do not send these.
  if (j === undefined) return {};
  if (!j || typeof j !== 'object' || Array.isArray(j)) throw new Bad(400, 'The details are not right.');
  const out = {};
  for (const [k, rule] of Object.entries(MORE)) {
    const v = typeof j[k] === 'string' ? j[k].trim() : '';
    if (!v) { if (NEED[cat].includes(k)) throw new Bad(400, 'Fill in every field marked with a star.'); continue; }
    if (Array.isArray(rule)) pick(v, 'A detail', rule);
    else if (rule ? !/^[1-9]\d*$/.test(v) || v.length > rule : v.length > 80) throw new Bad(400, 'A detail is not right.');
    out[k] = v;
  }
  return out;
}
/** Other cities the app works in, besides Hyderabad. */
const CITIES = [[17.9689, 79.5941], [18.4386, 79.1288], [18.6725, 78.0941], [17.2473, 80.1514], [16.7488, 77.985], [17.0575, 79.2684], [17.6248, 78.0866], [18.1019, 78.8521], [17.1405, 79.6236]];
const served = (lat, lng) => km(lat, lng, 17.4065, 78.4772) <= 45 || CITIES.some(([a, b]) => km(lat, lng, a, b) <= 20);
const km = (a, b, c, d) => {
  const r = Math.PI / 180, x = Math.sin(((c - a) * r) / 2) ** 2 + Math.cos(a * r) * Math.cos(c * r) * Math.sin(((d - b) * r) / 2) ** 2;
  return 12742 * Math.asin(Math.sqrt(x));
};

/** Beds in a room of each kind; 4+ rooms say how many they have. */
const BEDS = { Single: 1, '2 sharing': 2, '3 sharing': 3 };
/** Checks the rooms of a hostel. [kinds] are the sizes that have a price. */
function roomsOf(list, kinds) {
  if (!Array.isArray(list)) return [];
  if (list.length > 300) throw new Bad(400, 'That is too many rooms for one post.');
  const seen = new Set();
  return list.map((r) => {
    const no = text(r?.no, 'Room number', 1, 8), size = r.size;
    if (seen.has(no.toLowerCase())) throw new Bad(400, `Room ${no} is there twice.`);
    seen.add(no.toLowerCase());
    if (!kinds.includes(size)) throw new Bad(400, `Room ${no} needs a price for its type.`);
    const total = BEDS[size] ?? whole(r.total, `Beds in room ${no}`, 4, 30);
    return { no, size, total, free: whole(r.free, `Free beds in room ${no}`, 0, total) };
  }).sort((a, b) => a.no.localeCompare(b.no, 'en', { numeric: true }));
}
/** With rooms, the free beds of each kind are counted from them. */
function countBeds(d) {
  if (!d.rooms.length) return d;
  const free = (size) => d.rooms.reduce((n, r) => n + (r.size === size ? r.free : 0), 0);
  return { ...d, beds: free(d.size), options: d.options.map((o) => ({ ...o, beds: free(o.size) })) };
}

/** Days a guest house is full, as 2026-12-31, from yesterday on, so every time zone keeps today. */
function daysOf(list) {
  if (!Array.isArray(list)) return [];
  if (list.length > 400) throw new Bad(400, 'That is too many days.');
  const from = new Date(Date.now() - DAY).toISOString().slice(0, 10), to = new Date(Date.now() + 200 * DAY).toISOString().slice(0, 10);
  for (const d of list) if (typeof d !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(d) || new Date(`${d}T00:00:00Z`).toJSON()?.slice(0, 10) !== d) throw new Bad(400, 'A day is not right.');
  return [...new Set(list)].filter((d) => d >= from && d <= to).sort();
}
const clockOf = (v, name) => {
  if (typeof v !== 'string' || !/^([01]\d|2[0-3]):[0-5]\d$/.test(v)) throw new Bad(400, `${name} time is not right.`);
  return v;
};
const stayOf = (j) => ({ checkIn: clockOf(j.checkIn ?? '12:00', 'Check-in'), checkOut: clockOf(j.checkOut ?? '11:00', 'Check-out'), full: daysOf(j.full) });

function homeOf(j, userId) {
  const cat = pick(j.cat, 'Type', Object.keys(SIZES)), beds = SIZES[cat] === SHARE;
  const lat = Number(j.lat), lng = Number(j.lng);
  if (!served(lat, lng)) throw new Bad(400, 'That is too far from Hyderabad and the other cities in the app.');
  const photos = Array.isArray(j.photos) ? [...new Set(j.photos)] : [];
  if (photos.length < 1 || photos.length > 6) throw new Bad(400, 'Add 1 to 6 photos.');
  for (const p of photos) if (typeof p !== 'string' || !one('SELECT id FROM photos WHERE id = ? AND user = ?', p, userId)) throw new Bad(400, 'A photo is missing. Add it again.');
  const amenities = (Array.isArray(j.amenities) ? j.amenities : []).slice(0, 30).map((a) => text(a, 'Amenity', 1, 30));
  // Other kinds of room in the same place, each with its own price.
  const size = pick(j.size, 'Size', SIZES[cat]), seen = new Set([size]);
  const options = (Array.isArray(j.options) ? j.options : []).slice(0, 6).map((o) => {
    const kind = pick(o?.size, 'Room type', SIZES[cat]);
    if (seen.has(kind)) throw new Bad(400, `${kind} is there twice.`);
    seen.add(kind);
    return { size: kind, rent: whole(o.rent, 'Rent', 500, 9999999), beds: beds ? whole(o.beds ?? 0, 'Free beds', 0, 200) : 0 };
  });
  const rooms = beds ? roomsOf(j.rooms, [...seen]) : [];
  return countBeds({
    cat, options, rooms, more: moreOf(j.more, cat), ...(cat === 'guest' ? stayOf(j) : {}), title: text(j.title, 'Title', 5, 80), about: text(j.about, 'About', 0, 1500),
    rent: whole(j.rent, 'Rent', cat === 'guest' ? 100 : 500, 9999999), deposit: whole(j.deposit, 'Deposit', 0, 99999999), maintenance: whole(j.maintenance ?? 0, 'Maintenance', 0, 999999),
    size, furnishing: pick(j.furnishing, 'Furnishing', ['Furnished', 'Semi', 'Unfurnished']), tenants: pick(j.tenants, 'Who can stay', ['Anyone', 'Family', 'Bachelors', 'Boys', 'Girls']),
    amenities, photos, area: text(j.area, 'Area', 2, 40), address: text(j.address, 'Street or landmark', 5, 200), lat, lng, phone: mobileOf(j.phone),
    building: text(j.building, 'Building name', 0, 60), unit: beds || cat === 'guest' ? '' : text(j.unit, 'Number', 0, 12), showUnit: j.showUnit === true,
    floor: whole(j.floor ?? 0, 'Floor', 0, 60), floors: whole(j.floors ?? 0, 'Floors', 0, 60), beds: beds && !rooms.length ? whole(j.beds ?? 1, 'Free beds', 0, 200) : 0,
  });
}

const PEOPLE = (kind) => `(SELECT COUNT(*) FROM visits v WHERE v.home = h.id AND v.kind ${kind === 'view' ? "= 'view'" : "<> 'view'"})`;
const n1 = (sql, ...a) => Object.values(one(sql, ...a))[0];
const HOMES = `SELECT h.*, u.name AS ownerName, u.blocked AS ownerBlocked, u.profile, u.plan_ends AS planEnds, ${PEOPLE('view')} AS views, ${PEOPLE('call')} AS calls FROM homes h JOIN users u ON u.id = h.owner`;
/** Stops the same place being posted twice by one person or phone: same spot, floor and number. A hostel is one post with all its rooms. */
function refuseTwin(d, u, except = '') {
  const plain = (s) => (s ?? '').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
  for (const r of all("SELECT h.id, h.data FROM homes h WHERE h.deleted IS NULL AND h.ends > ? AND h.id <> ? AND (h.owner = ? OR h.id IN (SELECT home FROM publishes WHERE device = ? AND device <> ''))", Date.now(), except, u.id, u.device ?? '')) {
    const o = JSON.parse(r.data), a = plain(o.building), b = plain(d.building);
    if (km(o.lat, o.lng, d.lat, d.lng) > 0.08 || (a && b && a !== b) || plain(o.unit) !== plain(d.unit) || o.floor !== d.floor) continue;
    // Without a number, only the same type counts, and for guest houses the same kind of room.
    if (!plain(d.unit) && (o.cat !== d.cat || (d.cat === 'guest' && o.size !== d.size))) continue;
    throw new Bad(409, `You already posted this place: “${o.title}”. Edit that post, or change the floor or number if this is another one.`);
  }
}
/** What the app sees. The room or flat number stays private unless the owner shows it. */
function view(r, me) {
  const d = JSON.parse(r.data), mine = r.owner === me, p = JSON.parse(r.profile ?? '{}');
  if (!mine && !d.showUnit) d.unit = '';
  return { id: r.id, ownerId: r.owner, ownerName: r.ownerName, ownerPhoto: p.photo ?? '', ownerRole: p.role ?? '', tick: r.planEnds > Date.now(), options: [], rooms: [], more: {}, ...d, views: r.views ?? 0, postedAt: r.posted, endsAt: r.ends, rented: !!r.rented, ...(mine ? { hidden: r.hidden, calls: r.calls ?? 0 } : {}) };
}
/** What someone may have up at a time: posts, and rooms in hostels, where every room counts. The best plan that runs decides. */
const limitsOf = (u) => {
  const s = settings(), p = one("SELECT MAX(posts) AS posts, MAX(rooms) AS rooms FROM plans WHERE user = ? AND state = 'on' AND ends > ?", u.id, Date.now());
  return { posts: Math.max(s.freePosts, p.posts ?? 0), rooms: Math.max(s.freeRooms, p.rooms ?? 0) };
};
const sizeOf = (d) => (SIZES[d.cat] === SHARE ? { posts: 0, rooms: Math.max(1, d.rooms?.length ?? 0) } : { posts: 1, rooms: 0 });
/** Posts count for the person and for the phone, so a second account does not give more. A post counts for the usual days, or as long as it is up. Deleting it gives the place back. */
const left = (u, except = '') => {
  const s = settings(), t = Date.now(), most = limitsOf(u), l = all("SELECT p.user, p.at, h.id, h.ends, h.data FROM publishes p LEFT JOIN homes h ON h.id = p.home AND h.deleted IS NULL WHERE p.user = ? OR (p.device = ? AND p.device <> '')", u.id, u.device ?? '')
    .filter((p) => !except || p.id !== except).map((p) => ({ user: p.user, until: Math.max(p.at + s.postDays * DAY, p.ends ?? 0), ...(p.data ? sizeOf(JSON.parse(p.data)) : { posts: 1, rooms: 0 }) })).filter((p) => p.until > t).sort((a, b) => a.until - b.until);
  const posts = l.filter((p) => p.posts), rooms = l.reduce((n, p) => n + p.rooms, 0);
  return { left: Math.max(0, most.posts - posts.length), roomsLeft: Math.max(0, most.rooms - rooms), limits: most, elsewhere: l.filter((p) => p.user !== u.id).length, nextAt: posts.length >= most.posts ? posts[posts.length - most.posts].until : null };
};
/** Refuses a post that goes over the limit. A change that adds nothing is always fine. */
function refuseTooMany(d, u, except = '', was = null) {
  const need = sizeOf(d), had = was ? sizeOf(was) : { posts: 0, rooms: 0 };
  if (need.posts <= had.posts && need.rooms <= had.rooms) return;
  const l = left(u, except), more = 'Delete one, wait until one ends, or get a plan for more.';
  if (need.posts > l.left) throw new Bad(409, `You can have ${l.limits.posts} posts up at a time, and all are used${l.elsewhere ? ', counting other accounts on this phone' : ''}. ${more}`);
  if (need.rooms > l.roomsLeft) throw new Bad(409, `You can have ${l.limits.rooms} hostel rooms up at a time${l.elsewhere ? ', counting other accounts on this phone' : ''}. ${l.roomsLeft === 1 ? '1 is' : `${l.roomsLeft} are`} left and this post has ${need.rooms}. Remove some, or get a plan for more.`);
}
const latest = () => one('SELECT * FROM releases ORDER BY build DESC LIMIT 1');
const releaseView = (r) => r && { version: r.version, build: r.build, notes: r.notes, size: r.size, sha256: r.sha, at: r.at, required: !!r.required };

// ---- app API ----

const deviceOf = (req) => (/^[\w-]{16,80}$/.test(req.headers['x-device'] ?? '') ? req.headers['x-device'] : '');
const buildOf = (req) => Number(req.headers['x-app-build']) || 0;
/** Notes the phone and app a person uses. Blocked phones go no further. */
function onPhone(u, req) {
  u.device = deviceOf(req);
  u.build = buildOf(req);
  if (!u.device) return u;
  if (one('SELECT id FROM blocked_devices WHERE id = ?', u.device)) throw new Bad(403, 'This phone is blocked.');
  const t = Date.now(), seen = one('SELECT last FROM devices WHERE id = ? AND user = ?', u.device, u.id);
  if (!seen || t - seen.last > 36e5) run('INSERT INTO devices VALUES (?, ?, ?, ?) ON CONFLICT(id, user) DO UPDATE SET last = excluded.last', u.device, u.id, t, t);
  return u;
}
function userOf(req) {
  const t = /^Bearer ([\w-]{20,})$/.exec(req.headers.authorization ?? '')?.[1];
  const s = t && one("SELECT * FROM sessions WHERE hash = ? AND kind = 'user'", sha(t));
  const u = s && one('SELECT * FROM users WHERE id = ?', s.owner);
  if (!u) throw new Bad(401, 'Log in again.');
  if (u.blocked) throw new Bad(403, 'This account is blocked.');
  if (Date.now() - s.seen > 36e5) {
    run('UPDATE sessions SET seen = ? WHERE hash = ?', Date.now(), s.hash);
    run('UPDATE users SET seen = ? WHERE id = ?', Date.now(), u.id);
  }
  u.session = s.hash;
  return onPhone(u, req);
}
const me = (u) => ({ email: '', photo: '', role: '', about: '', ...JSON.parse(u.profile ?? '{}'), id: u.id, name: u.name, mobile: u.mobile, planEnds: u.plan_ends > Date.now() ? u.plan_ends : 0, plan: u.id ? one("SELECT plan FROM plans WHERE user = ? AND state = 'on' ORDER BY ends DESC LIMIT 1", u.id)?.plan ?? '' : '', asked: one("SELECT plan FROM plans WHERE user = ? AND state = 'asked'", u.id)?.plan ?? '' });
/** Turns a plan on, after one that still runs, and keeps the posts up as long. */
function startPlan(userId, plan, reqId, source = 'manual', ord = null) {
  const u = userOr404(userId), t = Date.now(), starts = Math.max(t, u.plan_ends), ends = starts + plan.days * DAY;
  if (reqId) run("UPDATE plans SET state = 'on', starts = ?, ends = ?, on_at = ? WHERE id = ?", starts, ends, t, reqId);
  else run("INSERT INTO plans(user, plan, price, state, at, starts, ends, days, posts, rooms, source, ord, on_at) VALUES (?, ?, ?, 'on', ?, ?, ?, ?, ?, ?, ?, ?, ?)", userId, plan.id, plan.price, t, starts, ends, plan.days, plan.posts, plan.rooms, source, ord, t);
  run('UPDATE users SET plan_ends = ? WHERE id = ?', ends, userId);
  run('UPDATE homes SET ends = MAX(ends, ?) WHERE owner = ? AND deleted IS NULL AND ends > ?', ends, userId, t);
}
/** Ends plans now: all of them, or only the one of an order. Posts fall back to the usual days, with a day left at least. */
function stopPlan(userId, ord) {
  const t = Date.now();
  run(`UPDATE plans SET ends = ? WHERE user = ? AND state = 'on' AND ends > ? ${ord ? 'AND ord = ?' : ''}`, t, userId, t, ...(ord ? [ord] : []));
  const ends = one("SELECT MAX(ends) AS e FROM plans WHERE user = ? AND state = 'on' AND ends > ?", userId, t).e ?? 0;
  run('UPDATE users SET plan_ends = ? WHERE id = ?', ends, userId);
  run('UPDATE homes SET ends = MIN(ends, MAX(posted + ?, ?, ?)) WHERE owner = ? AND ends > ?', settings().postDays * DAY, t + DAY, ends, userId, t);
}

// ---- payments ----

const payKeys = keyStore(join(DATA, 'pay.json'));
/** Test keys take no real money, so only the tester's own number can use them. */
const isTest = (k) => GATES[k.gate].modeOf(k) === 'test';
const canPay = (u) => { const k = payKeys.get(); return !!k && (!isTest(k) || k.tester === u.mobile); };
const note = (ord, what, text = null) => run('INSERT INTO order_events(ord, what, note, at) VALUES (?, ?, ?, ?)', ord, what, text, Date.now());
const orderView = (o) => ({ id: o.id, plan: o.plan, title: PLANS.find((p) => p.id === o.plan)?.title ?? o.plan, price: o.price, days: o.days, state: o.state, method: o.method, note: o.note, refunded: o.refunded, at: o.at, done: o.done, tries: o.tries });

/** Asks the payment company what was really paid for an order, and starts the plan if it was. The browser's word is never enough. */
async function settle(id) {
  const o = one('SELECT * FROM orders WHERE id = ?', id), keys = payKeys.get();
  if (!o?.ref || !keys || ['paid', 'refunded'].includes(o.state) || o.gate !== keys.gate || !!o.test !== isTest(keys)) return o;
  const p = await GATES[o.gate].find(keys, o);
  if (p) {
    tx(() => {
      // Only the first of several answers for one order gets through here.
      if (!run("UPDATE orders SET state = 'paid', payment = ?, method = ?, note = NULL, done = ? WHERE id = ? AND state NOT IN ('paid', 'refunded')", p.id, String(p.method ?? '').slice(0, 20), Date.now(), o.id).changes) return;
      startPlan(o.user, { ...o, id: o.plan }, null, o.test ? 'test' : 'online', o.id);
      run("DELETE FROM plans WHERE user = ? AND state = 'asked'", o.user);
      note(o.id, 'paid', p.id);
    });
  }
  return one('SELECT * FROM orders WHERE id = ?', id);
}
const checked = new Map();
/** At most every four seconds for one order, however often the app asks. */
async function settleSoon(id) {
  const t = Date.now();
  if (t - (checked.get(id) ?? 0) > 4000) {
    checked.set(id, t);
    if (checked.size > 5000) checked.clear();
    try { await settle(id); } catch (e) { if (!(e instanceof PayError)) throw e; }
  }
  return one('SELECT * FROM orders WHERE id = ?', id);
}
/** Finds payments whose answer never reached us, for a day after they were started. */
async function catchUp() {
  for (const o of all("SELECT id FROM orders WHERE state NOT IN ('paid', 'refunded') AND ref IS NOT NULL AND at > ? ORDER BY at DESC LIMIT 100", Date.now() - DAY)) {
    try { await settle(o.id); } catch (e) { if (!(e instanceof PayError)) console.error('catchUp', e); if (e.status === 0 || e.status === 401) return; }
  }
}
/** Money that went back. With all of it, the plan ends too. */
const giveBack = (o, back) => tx(() => {
  if (!['paid', 'refunded'].includes(o.state) || o.refunded >= back) return;
  run('UPDATE orders SET refunded = ?, state = ? WHERE id = ?', back, back >= o.price ? 'refunded' : 'paid', o.id);
  note(o.id, 'refunded', `₹${back}`);
  if (back >= o.price) stopPlan(o.user, o.id);
});
/** Where people reach this server, for coming back from a payment. */
const SITE = process.env.SITE || 'https://rentals.dmflowapp.in';
/** An order by its long secret name, as the payment page has no login. */
const orderOr404 = (id) => one('SELECT * FROM orders WHERE id = ?', id) ?? (() => { throw new Bad(404, 'That payment is not here.'); })();
const bannersNow = () => { const t = Date.now(); return all("SELECT id, kind, place, title, button, photo, link, look FROM banners WHERE running = 1 AND starts <= ? AND (ends IS NULL OR ends > ?) ORDER BY sort, id DESC LIMIT 20", t, t); };
const mineOr404 = (u, homeId) => {
  const h = one('SELECT * FROM homes WHERE id = ? AND owner = ? AND deleted IS NULL', homeId, u.id);
  if (!h) throw new Bad(404, 'That post is gone.');
  return h;
};
/** Older apps would show a shop as a hostel, so they do not get shops. */
const known = (u) => (h) => u.build >= 9 || !(h.cat in SHOPS);
/** Everything the app shows, in one go. */
const sync = (u) => ({
  user: { ...me(u), payOnline: canPay(u) }, ...((l) => ({ config: { ...config(), maxPosts: l.limits.posts }, ...l }))(left(u)), now: Date.now(),
  homes: all(`${HOMES} WHERE h.deleted IS NULL AND h.hidden IS NULL AND h.rented = 0 AND h.ends > ? AND u.blocked = 0 ORDER BY h.posted DESC LIMIT 1000`, Date.now()).map((r) => view(r, u.id)).filter(known(u)),
  mine: all(`${HOMES} WHERE h.owner = ? AND h.deleted IS NULL ORDER BY h.posted DESC LIMIT 200`, u.id).map((r) => view(r, u.id)).filter(known(u)),
});
function config() {
  const { postDays, freePosts, freeRooms, examples, notice, supportPhone, upi, upiName, payLink } = settings();
  const all = one('SELECT MAX(build) AS b FROM releases WHERE required = 1')?.b ?? 0;
  return { postDays, maxPosts: freePosts, freePosts, freeRooms, examples, notice, supportPhone, upi, upiName, payLink, plans: plansNow(), banners: bannersNow(), release: releaseView(latest()) ?? null, minBuild: all };
}

function savePhoto(b, owner) {
  const hex = b.subarray(0, 12).toString('hex');
  const ext = hex.startsWith('ffd8ff') ? 'jpg' : hex.startsWith('89504e470d0a1a0a') ? 'png' : hex.startsWith('52494646') && hex.endsWith('57454250') ? 'webp' : null;
  if (!ext) throw new Bad(400, 'Use a JPG, PNG or WebP photo.');
  const name = `${id()}${id()}.${ext}`;
  writeFileSync(join(DATA, 'photos', name), b);
  run('INSERT INTO photos VALUES (?, ?, ?)', name, owner, Date.now());
  return name;
}

const api = {
  'GET /api/config': () => config(),
  'POST /api/signup': async (req) => {
    const j = await body(req);
    limit(`signup:${ipOf(req)}`, 20, 36e5);
    if (!settings().signups) throw new Bad(403, 'New accounts are closed for now.');
    const name = text(j.name, 'Name', 2, 50), mobile = mobileOf(j.mobile), pass = await hashPass(passOf(j.password));
    if (one('SELECT id FROM users WHERE mobile = ?', mobile)) throw new Bad(409, 'This number already has an account. Log in instead.');
    const u = { id: id(), name, mobile };
    if (one('SELECT id FROM blocked_devices WHERE id = ?', deviceOf(req))) throw new Bad(403, 'This phone is blocked.');
    run('INSERT INTO users(id, name, mobile, pass, created, seen) VALUES (?, ?, ?, ?, ?, ?)', u.id, name, mobile, pass, Date.now(), Date.now());
    onPhone(u, req);
    return { token: newSession('user', u.id), ...sync(u) };
  },
  'POST /api/login': async (req) => {
    const j = await body(req), mobile = mobileOf(j.mobile);
    limit(`login:${mobile}`, 8, 9e5);
    limit(`login:${ipOf(req)}`, 60, 9e5);
    const u = one('SELECT * FROM users WHERE mobile = ?', mobile);
    if (!(await checkPass(String(j.password ?? ''), u?.pass))) throw new Bad(401, 'Mobile number or password is wrong.');
    if (u.blocked) throw new Bad(403, 'This account is blocked.');
    hits.delete(`login:${mobile}`);
    onPhone(u, req);
    return { token: newSession('user', u.id), ...sync(u) };
  },
  'POST /api/logout': (req) => (run('DELETE FROM sessions WHERE hash = ?', userOf(req).session), { ok: true }),
  'GET /api/sync': (req) => sync(userOf(req)),
  'PATCH /api/me': async (req) => {
    const u = userOf(req), j = await body(req);
    if (j.name !== undefined) run('UPDATE users SET name = ? WHERE id = ?', text(j.name, 'Name', 2, 50), u.id);
    const p = JSON.parse(u.profile), was = JSON.stringify(p);
    if (j.photo !== undefined) {
      if (j.photo !== '' && !one('SELECT id FROM photos WHERE id = ? AND user = ?', String(j.photo), u.id)) throw new Bad(400, 'The photo is missing. Add it again.');
      p.photo = j.photo;
    }
    if (j.email !== undefined) {
      p.email = text(j.email, 'Email', 0, 100);
      if (p.email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(p.email)) throw new Bad(400, 'That email is not right.');
    }
    if (j.role !== undefined) p.role = pick(j.role, 'What you do', ['', 'Looking for a place', 'Owner', 'Agent']);
    if (j.about !== undefined) p.about = text(j.about, 'About you', 0, 200);
    // Lets owners see their name and number when they open a home. Off until the person turns it on.
    if (j.open !== undefined) p.open = j.open === true;
    if (JSON.stringify(p) !== was) run('UPDATE users SET profile = ? WHERE id = ?', JSON.stringify(p), u.id);
    if (j.password !== undefined) {
      limit(`pass:${u.id}`, 8, 9e5);
      if (!(await checkPass(String(j.current ?? ''), u.pass))) throw new Bad(400, 'Your current password is wrong.');
      run('UPDATE users SET pass = ? WHERE id = ?', await hashPass(passOf(j.password)), u.id);
      run("DELETE FROM sessions WHERE kind = 'user' AND owner = ? AND hash <> ?", u.id, u.session);
    }
    return { user: { ...me(one('SELECT * FROM users WHERE id = ?', u.id)), payOnline: canPay(u) } };
  },
  'POST /api/photos': async (req) => {
    const u = userOf(req);
    limit(`photo:${u.id}`, 120, 36e5);
    return { id: savePhoto(await read(req, 8e6), u.id) };
  },
  'POST /api/homes': async (req) => {
    const u = userOf(req), j = await body(req), h = homeOf(j, u.id);
    return tx(() => {
      refuseTwin(h, u);
      refuseTooMany(h, u);
      const now = Date.now(), hid = id();
      run('INSERT INTO homes(id, owner, data, posted, ends) VALUES (?, ?, ?, ?, ?)', hid, u.id, JSON.stringify(h), now, Math.max(now + settings().postDays * DAY, one('SELECT plan_ends FROM users WHERE id = ?', u.id).plan_ends));
      run('INSERT INTO publishes(user, at, device, home) VALUES (?, ?, ?, ?)', u.id, now, u.device, hid);
      return { id: hid, ...sync(u) };
    });
  },
  'PUT /api/homes/:id': async (req, hid) => {
    const u = userOf(req), h = mineOr404(u, hid);
    if (h.ends <= Date.now()) throw new Bad(409, 'This post has expired. Post it again.');
    const j = await body(req), d = homeOf(j, u.id), was = JSON.parse(h.data);
    // An older app does not know the extra answers, so they stay.
    if (j.more === undefined && was.more && was.cat === d.cat) d.more = was.more;
    refuseTwin(d, u, hid);
    refuseTooMany(d, u, hid, was);
    run('UPDATE homes SET data = ? WHERE id = ?', JSON.stringify(d), hid);
    return sync(u);
  },
  // Who opened my post. Names and numbers only of people who got in touch, asked for a call, or allow it; the others are a number.
  'GET /api/homes/:id/visitors': (req, hid) => {
    const u = userOf(req);
    mineOr404(u, hid);
    const by = new Map();
    for (const v of all('SELECT v.*, u.name, u.mobile, u.profile FROM visits v JOIN users u ON u.id = v.user WHERE v.home = ? AND u.blocked = 0 ORDER BY v.at DESC', hid)) {
      const p = JSON.parse(v.profile), x = by.get(v.user) ?? { name: v.name, photo: p.photo ?? '', mobile: v.mobile, at: v.at, kinds: [], times: 0, ok: p.open === true };
      x.kinds.push(v.kind);
      if (v.kind === 'view') x.times = v.n; else x.ok = true;
      by.set(v.user, x);
    }
    const l = [...by.values()], people = l.filter((x) => x.ok).map(({ ok, ...x }) => x);
    return { views: l.filter((x) => x.kinds.includes('view')).length, calls: l.filter((x) => x.kinds.some((k) => k !== 'view')).length, people: people.slice(0, 200), hidden: l.length - people.length };
  },
  'POST /api/pay': async (req) => {
    const u = userOf(req), want = (await body(req)).plan, plan = plansNow().find((p) => p.id === want), keys = payKeys.get();
    if (!plan) throw new Bad(400, 'Choose a plan.');
    if (!canPay(u)) throw new Bad(409, 'Online payment is not open yet.');
    limit(`pay:${u.id}`, 20, DAY);
    const oid = randomBytes(24).toString('base64url');
    run("INSERT INTO orders(id, user, plan, price, days, posts, rooms, test, gate, state, at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'new', ?)", oid, u.id, plan.id, plan.price, plan.days, plan.posts, plan.rooms, isTest(keys) ? 1 : 0, keys.gate, Date.now());
    note(oid, 'started');
    try {
      const o = await GATES[keys.gate].create(keys, { id: oid, price: plan.price, user: u.id, name: u.name, mobile: u.mobile, note: `${plan.title}, ${plan.name}`, back: `${SITE}/pay/${oid}` });
      run('UPDATE orders SET ref = ?, session = ? WHERE id = ?', o.ref, o.session ?? null, oid);
    } catch (e) {
      if (!(e instanceof PayError)) throw e;
      console.error(new Date().toISOString(), 'order', e.status, e.message);
      run("UPDATE orders SET state = 'failed', note = ? WHERE id = ?", e.message, oid);
      note(oid, 'failed', e.message);
      throw new Bad(502, 'Payments do not answer right now. Nothing was charged. Try again in a few minutes.');
    }
    return { id: oid, path: `/pay/${oid}` };
  },
  'GET /api/pay/:id': async (req, oid) => {
    const u = userOf(req);
    if (orderOr404(oid).user !== u.id) throw new Bad(404, 'That payment is not here.');
    return orderView(await settleSoon(oid));
  },
  'GET /api/payments': (req) => {
    const u = userOf(req);
    return {
      orders: all('SELECT * FROM orders WHERE user = ? ORDER BY at DESC LIMIT 100', u.id).map(orderView),
      plans: all("SELECT plan, price, source, starts, ends FROM plans WHERE user = ? AND state = 'on' ORDER BY ends DESC LIMIT 100", u.id).map((p) => ({ ...p, title: PLANS.find((x) => x.id === p.plan)?.title ?? p.plan })),
    };
  },
  // The payment page. The long name in its address is the key to it.
  'GET /api/checkout/:id': async (req, oid) => {
    limit(`checkout:${ipOf(req)}`, 300, 36e5);
    // Looks for the money itself once the payment window was opened, so the page does not depend on the app.
    const first = orderOr404(oid), o = first.tries ? await settleSoon(oid) : first, u = one('SELECT name, mobile FROM users WHERE id = ?', o.user), keys = payKeys.get();
    if (!keys || !o.ref || keys.gate !== o.gate) throw new Bad(409, 'This payment cannot go on. Start again from the app.');
    return { ...GATES[o.gate].page(keys, o), ...orderView(o), gate: o.gate, gateName: GATES[o.gate].name, name: u.name, mobile: u.mobile, test: !!o.test };
  },
  // Only for the history: these never start a plan.
  'POST /api/checkout/:id/event': async (req, oid) => {
    limit(`checkout:${ipOf(req)}`, 300, 36e5);
    const o = orderOr404(oid), j = await body(req), what = pick(j.what, 'Event', ['open', 'closed', 'failed']), why = text(j.note ?? '', 'Note', 0, 200);
    if (['paid', 'refunded'].includes(o.state) || n1('SELECT COUNT(*) FROM order_events WHERE ord = ?', oid) > 60) return { ok: true };
    run('UPDATE orders SET state = ?, note = ?, tries = tries + ? WHERE id = ?', what, why || null, what === 'open' ? 1 : 0, oid);
    note(oid, what, why || null);
    return { ok: true };
  },
  'POST /api/checkout/:id/done': async (req, oid) => {
    limit(`checkout:${ipOf(req)}`, 300, 36e5);
    // The page only says that something happened. Whether money came in is asked from the payment company.
    const o = orderOr404(oid);
    try { return orderView(await settle(oid)); } catch (e) { if (e instanceof PayError) return orderView(o); throw e; }
  },
  // The payment company calls here: /api/gateway/razorpay
  'POST /api/gateway/:id': async (req, gate) => {
    const raw = await read(req, 1e6), keys = payKeys.get();
    if (keys?.gate !== gate) throw new Bad(400, 'Not in use.');
    let e;
    try { e = GATES[gate].hook(keys, req.headers, raw); } catch { throw new Bad(400, 'Bad signature.'); }
    const o = e && one('SELECT * FROM orders WHERE gate = ? AND ref = ?', gate, e.ref);
    if (!o) return { ok: true };
    if (e.what === 'paid') {
      try { await settle(o.id); } catch (x) { if (x instanceof PayError) throw new Bad(503, 'Try again.'); throw x; }
    } else if (e.what === 'failed' && !['paid', 'refunded'].includes(o.state)) {
      const why = String(e.note ?? '').slice(0, 200) || null;
      run("UPDATE orders SET state = 'failed', note = ? WHERE id = ?", why, o.id);
      note(o.id, 'failed', why);
    } else if (e.what === 'refund' && e.payment === o.payment) giveBack(o, e.back);
    return { ok: true };
  },
  'POST /api/banners/:id/hit': async (req, bid) => {
    const u = userOf(req), kind = pick((await body(req)).kind, 'Kind', ['view', 'click']);
    limit(`banner:${u.id}`, 300, 36e5);
    run(`UPDATE banners SET ${kind}s = ${kind}s + 1 WHERE id = ?`, Number(bid));
    return { ok: true };
  },
  'POST /api/plan': async (req) => {
    const u = userOf(req), want = (await body(req)).plan, plan = plansNow().find((p) => p.id === want);
    limit(`plan:${u.id}`, 20, DAY);
    if (!plan) throw new Bad(400, 'Choose a plan.');
    // Nothing starts here: the team turns it on once the payment is in.
    tx(() => {
      run("DELETE FROM plans WHERE user = ? AND state = 'asked'", u.id);
      run("INSERT INTO plans(user, plan, price, state, at, days, posts, rooms) VALUES (?, ?, ?, 'asked', ?, ?, ?, ?)", u.id, plan.id, plan.price, Date.now(), plan.days, plan.posts, plan.rooms);
    });
    return sync(u);
  },
  'POST /api/homes/:id/rooms': async (req, hid) => {
    const u = userOf(req), h = mineOr404(u, hid), d = { options: [], rooms: [], ...JSON.parse(h.data) };
    if (h.ends <= Date.now()) throw new Bad(409, 'This post has expired. Post it again.');
    if (SIZES[d.cat] !== SHARE) throw new Bad(400, 'Only hostels and co-living have rooms.');
    const rooms = roomsOf((await body(req)).rooms, [d.size, ...d.options.map((o) => o.size)]);
    if (!rooms.length) throw new Bad(400, 'Keep at least one room.');
    refuseTooMany({ ...d, rooms }, u, hid, d);
    run('UPDATE homes SET data = ? WHERE id = ?', JSON.stringify(countBeds({ ...d, rooms })), hid);
    return sync(u);
  },
  'POST /api/homes/:id/days': async (req, hid) => {
    const u = userOf(req), h = mineOr404(u, hid), d = JSON.parse(h.data);
    if (h.ends <= Date.now()) throw new Bad(409, 'This post has expired. Post it again.');
    if (d.cat !== 'guest') throw new Bad(400, 'Only guest houses have days.');
    run('UPDATE homes SET data = ? WHERE id = ?', JSON.stringify({ ...d, ...stayOf({ ...d, ...(await body(req)) }) }), hid);
    return sync(u);
  },
  'POST /api/homes/:id/rented': async (req, hid) => {
    const u = userOf(req);
    mineOr404(u, hid);
    run('UPDATE homes SET rented = ? WHERE id = ?', (await body(req)).rented === true ? 1 : 0, hid);
    return sync(u);
  },
  'DELETE /api/homes/:id': (req, hid) => {
    const u = userOf(req);
    mineOr404(u, hid);
    run('UPDATE homes SET deleted = ? WHERE id = ?', Date.now(), hid);
    run('DELETE FROM publishes WHERE home = ?', hid);
    return sync(u);
  },
  'POST /api/homes/:id/visit': async (req, hid) => {
    const u = userOf(req), kind = pick((await body(req)).kind, 'Kind', ['view', 'call', 'whatsapp', 'callme']), h = one('SELECT owner FROM homes WHERE id = ?', hid);
    limit(`visit:${u.id}`, 600, 36e5);
    // Owners looking at their own homes don't count.
    if (h && h.owner !== u.id) run('INSERT INTO visits VALUES (?, ?, ?, 1, ?) ON CONFLICT(home, user, kind) DO UPDATE SET n = n + 1, at = excluded.at', hid, u.id, kind, Date.now());
    return { ok: true };
  },
  'POST /api/homes/:id/report': async (req, hid) => {
    const u = userOf(req), reason = text((await body(req)).reason, 'Reason', 3, 300);
    limit(`report:${u.id}`, 20, DAY);
    if (!one('SELECT id FROM homes WHERE id = ?', hid)) throw new Bad(404, 'That post is gone.');
    run('INSERT INTO reports(home, user, reason, at) VALUES (?, ?, ?, ?) ON CONFLICT(home, user) DO UPDATE SET reason = excluded.reason, at = excluded.at, done = 0', hid, u.id, reason, Date.now());
    return { ok: true };
  },
};

// ---- admin API ----

/** An admin stays logged in this long after the last visit. */
const ADMIN_STAY = 60 * DAY;

function adminOf(req) {
  const t = /^Bearer ([\w-]{20,})$/.exec(req.headers.authorization ?? '')?.[1];
  const s = t && one("SELECT * FROM sessions WHERE hash = ? AND kind = 'admin' AND seen > ?", sha(t), Date.now() - ADMIN_STAY);
  const a = s && one('SELECT * FROM admins WHERE id = ?', s.owner);
  if (!a) throw new Bad(401, 'Log in again.');
  run('UPDATE sessions SET seen = ? WHERE hash = ?', Date.now(), s.hash);
  a.session = s.hash;
  return a;
}
const log = (a, what) => run('INSERT INTO activity(admin, what, at) VALUES (?, ?, ?)', a.name, what, Date.now());
const n = (sql, ...a) => Object.values(one(sql, ...a))[0];
/** Lists show 200; a download takes everything. */
const most = (url) => (url.searchParams.has('all') ? 1e6 : 200);
const titleOf = (h) => JSON.parse(h.data).title;
const homeOr404 = (hid) => one('SELECT * FROM homes WHERE id = ? AND deleted IS NULL', hid) ?? (() => { throw new Bad(404, 'That post is gone.'); })();
const userOr404 = (uid) => one('SELECT * FROM users WHERE id = ?', uid) ?? (() => { throw new Bad(404, 'That account is gone.'); })();

function bannerOf(j) {
  const link = text(j.link ?? '', 'Link', 0, 300), photo = String(j.photo ?? '');
  if (link && !/^(plan|post|shops)$/.test(link) && !(link.startsWith('cat:') && SIZES[link.slice(4)]) && !/^https:\/\/[^\s"'<>]+$/.test(link)) throw new Bad(400, 'A link starts with https://');
  if (!one("SELECT id FROM photos WHERE id = ? AND user = 'team'", photo)) throw new Bad(400, 'Add a picture.');
  const when = (v) => (v == null ? null : whole(v, 'Date', 0, 4e12)), starts = when(j.starts) ?? 0, ends = when(j.ends);
  if (ends && ends <= starts) throw new Bad(400, 'The last day must be after the first.');
  return { kind: pick(j.kind, 'Kind', ['banner', 'ad']), place: pick(j.place, 'Place', ['home', 'explore']), title: text(j.title, 'Title', 2, 60), button: text(j.button ?? '', 'Button', 0, 24), photo, link, look: pick(j.look, 'Colour', ['black', 'white', 'red', 'green', 'gold']), running: j.running ? 1 : 0, starts, ends, sort: whole(j.sort ?? 0, 'Order', 0, 999) };
}

/** Adds a build and makes it the one people download. */
export function addRelease(tmp, { version, build, notes, required }) {
  version = text(version, 'Version', 1, 20);
  if (!/^\d+\.\d+\.\d+$/.test(version)) throw new Bad(400, 'Write the version like 1.2.0.');
  whole(build, 'Build number', 1, 1e6);
  notes = text(notes ?? '', 'Notes', 0, 1000);
  if (build <= (latest()?.build ?? 0)) throw new Bad(409, `Use a build number above ${latest().build}.`);
  const b = readFileSync(tmp);
  if (b.length < 1e5 || b.subarray(0, 4).toString('hex') !== '504b0304') throw new Bad(400, 'That is not an APK file.');
  renameSync(tmp, join(DATA, 'apk', `${build}.apk`));
  run('INSERT INTO releases VALUES (?, ?, ?, ?, ?, ?, ?)', build, version, notes, required ? 1 : 0, b.length, sha(b), Date.now());
  return releaseView(latest());
}

const admin = {
  'GET /admin/api/state': () => ({ setup: !one('SELECT id FROM admins LIMIT 1') }),
  'POST /admin/api/setup': async (req) => {
    const j = await body(req);
    limit(`setup:${ipOf(req)}`, 6, 9e5);
    if (one('SELECT id FROM admins LIMIT 1')) throw new Bad(409, 'The dashboard is already set up. Log in.');
    if (sha(String(j.code ?? '').trim()) !== sha(readFileSync(CODE, 'utf8').trim())) throw new Bad(403, 'That setup code is not right.');
    const a = { id: id(), name: text(j.name, 'User name', 3, 30) };
    if (typeof j.password !== 'string' || j.password.length < 10) throw new Bad(400, 'Use a password with 10 or more characters.');
    const pass = await hashPass(passOf(j.password));
    tx(() => {
      if (one('SELECT id FROM admins LIMIT 1')) throw new Bad(409, 'The dashboard is already set up. Log in.');
      run('INSERT INTO admins VALUES (?, ?, ?, ?)', a.id, a.name, pass, Date.now());
    });
    rmSync(CODE, { force: true });
    log(a, 'Set up the dashboard');
    return { token: newSession('admin', a.id), name: a.name };
  },
  'POST /admin/api/login': async (req) => {
    const j = await body(req);
    limit(`admin:${ipOf(req)}`, 10, 9e5);
    limit('admin:all', 100, 9e5);
    const a = one('SELECT * FROM admins WHERE name = ?', String(j.name ?? '').trim());
    if (!(await checkPass(String(j.password ?? ''), a?.pass))) throw new Bad(401, 'User name or password is wrong.');
    return { token: newSession('admin', a.id), name: a.name };
  },
  'POST /admin/api/logout': (req) => (run('DELETE FROM sessions WHERE hash = ?', adminOf(req).session), { ok: true }),
  'POST /admin/api/password': async (req) => {
    const a = adminOf(req), j = await body(req);
    limit(`apass:${a.id}`, 8, 9e5);
    if (!(await checkPass(String(j.current ?? ''), a.pass))) throw new Bad(400, 'Your current password is wrong.');
    if (typeof j.password !== 'string' || j.password.length < 10) throw new Bad(400, 'Use a password with 10 or more characters.');
    run('UPDATE admins SET pass = ? WHERE id = ?', await hashPass(passOf(j.password)), a.id);
    run("DELETE FROM sessions WHERE kind = 'admin' AND owner = ? AND hash <> ?", a.id, a.session);
    log(a, 'Changed the admin password');
    return { ok: true };
  },
  'GET /admin/api/overview': (req) => {
    adminOf(req);
    const t = Date.now(), live = 'FROM homes h JOIN users u ON u.id = h.owner WHERE h.deleted IS NULL AND h.hidden IS NULL AND h.rented = 0 AND u.blocked = 0 AND h.ends > ?';
    return {
      users: n('SELECT COUNT(*) FROM users'), newUsers: n('SELECT COUNT(*) FROM users WHERE created > ?', t - 7 * DAY), active: n('SELECT COUNT(*) FROM users WHERE seen > ?', t - 7 * DAY),
      live: n(`SELECT COUNT(*) ${live}`, t), endingSoon: n(`SELECT COUNT(*) ${live} AND h.ends < ?`, t, t + DAY), posted: n('SELECT COUNT(*) FROM publishes WHERE at > ?', t - 7 * DAY),
      reports: n('SELECT COUNT(*) FROM reports WHERE done = 0'), planAsks: n("SELECT COUNT(*) FROM plans WHERE state = 'asked'"), revenue: n("SELECT COALESCE(SUM(p.price - COALESCE(o.refunded, 0)), 0) FROM plans p LEFT JOIN orders o ON o.id = p.ord WHERE p.on_at > ? AND p.source IN ('online', 'manual')", t - 30 * DAY), planOn: n('SELECT COUNT(*) FROM users WHERE plan_ends > ?', t), downloads: count('downloads'), release: releaseView(latest()) ?? null,
      activity: all('SELECT admin, what, at FROM activity ORDER BY id DESC LIMIT 12'),
    };
  },
  'GET /admin/api/homes': (req, _, url) => {
    adminOf(req);
    const t = Date.now(), find = `%${(url.searchParams.get('q') ?? '').slice(0, 60)}%`, show = url.searchParams.get('show');
    const where = { live: `h.hidden IS NULL AND h.rented = 0 AND u.blocked = 0 AND h.ends > ${t}`, hidden: 'h.hidden IS NOT NULL', rented: 'h.rented = 1', expired: `h.ends <= ${t}`, shops: `json_extract(h.data, '$.cat') IN (${Object.keys(SHOPS).map((k) => `'${k}'`)})` }[show] ?? '1';
    return all(`SELECT h.*, u.name AS ownerName, u.mobile, u.blocked AS ownerBlocked, (SELECT COUNT(*) FROM reports r WHERE r.home = h.id AND r.done = 0) AS reports, ${PEOPLE('view')} AS views, ${PEOPLE('call')} AS calls FROM homes h JOIN users u ON u.id = h.owner WHERE h.deleted IS NULL AND ${where} AND (h.data LIKE ? OR u.name LIKE ? OR u.mobile LIKE ?) ORDER BY h.posted DESC LIMIT ?`, find, find, find, most(url))
      .map((r) => ({ ...view(r, r.owner), mobile: r.mobile, ownerBlocked: !!r.ownerBlocked, reports: r.reports, views: r.views, calls: r.calls }));
  },
  // Changes a post for its owner: only the parts that are sent.
  'PUT /admin/api/homes/:id': async (req, hid) => {
    const a = adminOf(req), j = await body(req), h = homeOr404(hid), was = JSON.parse(h.data), d = homeOf({ ...was, more: undefined, ...j }, h.owner);
    // Posts from older apps lack answers that are needed now; that should not stop a small change.
    if (j.more === undefined) d.more = was.more ?? {};
    run('UPDATE homes SET data = ? WHERE id = ?', JSON.stringify(d), hid);
    log(a, `Edited “${d.title}”`);
    return { ok: true };
  },
  'POST /admin/api/homes/:id/photo': async (req, hid) => {
    const a = adminOf(req), h = homeOr404(hid), d = JSON.parse(h.data);
    if (d.photos.length >= 6) throw new Bad(409, 'This post already has 6 photos.');
    const name = savePhoto(await read(req, 8e6), h.owner);
    // Read again: the owner may have changed the post while the photo came in.
    const now = JSON.parse(homeOr404(hid).data);
    run('UPDATE homes SET data = ? WHERE id = ?', JSON.stringify({ ...now, photos: [...now.photos, name].slice(0, 6) }), hid);
    log(a, `Added a photo to “${d.title}”`);
    return { id: name };
  },
  'POST /admin/api/homes/:id': async (req, hid) => {
    const a = adminOf(req), j = await body(req), h = homeOr404(hid), name = titleOf(h);
    if (j.action === 'hide') run('UPDATE homes SET hidden = ? WHERE id = ?', text(j.reason, 'Reason', 3, 200), hid);
    else if (j.action === 'show') run('UPDATE homes SET hidden = NULL WHERE id = ?', hid);
    else if (j.action === 'extend') run('UPDATE homes SET ends = ? WHERE id = ?', Math.max(h.ends, Date.now()) + settings().postDays * DAY, hid);
    else if (j.action === 'delete') run('UPDATE homes SET deleted = ? WHERE id = ?', Date.now(), hid);
    else throw new Bad(400, 'Bad request.');
    log(a, `${{ hide: 'Hid', show: 'Showed', extend: 'Extended', delete: 'Deleted' }[j.action]} “${name}”`);
    return { ok: true };
  },
  // Views and calls count people, so one person looking ten times is one.
  'GET /admin/api/posters': (req) => {
    adminOf(req);
    return all(`SELECT u.id, u.name, u.mobile, u.blocked, json_extract(u.profile, '$.photo') AS photo, u.plan_ends AS planEnds, COUNT(h.id) AS posts, SUM(h.hidden IS NULL AND h.rented = 0 AND h.ends > ${Date.now()}) AS live, SUM(${PEOPLE('view')}) AS views, SUM(${PEOPLE('call')}) AS calls, MAX(h.posted) AS last FROM users u JOIN homes h ON h.owner = u.id AND h.deleted IS NULL GROUP BY u.id ORDER BY last DESC LIMIT 200`);
  },
  'GET /admin/api/posters/:id': (req, uid) => {
    adminOf(req);
    const u = userOr404(uid), t = Date.now();
    return {
      ...me(u), blocked: !!u.blocked, created: u.created, seen: u.seen,
      plans: all('SELECT id, plan, price, state, source, at, starts, ends FROM plans WHERE user = ? ORDER BY id DESC LIMIT 50', uid),
      orders: all('SELECT * FROM orders WHERE user = ? ORDER BY at DESC LIMIT 100', uid).map(orderView),
      // Other accounts that were used on the same phones.
      phones: all('SELECT d.id, d.first, d.last, b.id IS NOT NULL AS blocked FROM devices d LEFT JOIN blocked_devices b ON b.id = d.id WHERE d.user = ? ORDER BY d.last DESC LIMIT 20', uid).map(({ id: dev, ...p }) => ({ ...p, others: all('SELECT u.id, u.name, u.mobile FROM devices d JOIN users u ON u.id = d.user WHERE d.id = ? AND d.user <> ? LIMIT 20', dev, uid) })),
      deleted: all('SELECT data, posted, deleted FROM homes WHERE owner = ? AND deleted IS NOT NULL ORDER BY deleted DESC LIMIT 100', uid).map((h) => { const d = JSON.parse(h.data); return { title: d.title, cat: d.cat, area: d.area, rent: d.rent, posted: h.posted, deleted: h.deleted }; }),
      homes: all(`SELECT h.id, h.data, h.posted, h.ends, h.rented, h.hidden, ${PEOPLE('view')} AS views, ${PEOPLE('call')} AS calls FROM homes h WHERE h.owner = ? AND h.deleted IS NULL ORDER BY h.posted DESC LIMIT 200`, uid)
        .map((h) => { const d = JSON.parse(h.data); return { id: h.id, title: d.title, photo: d.photos[0], area: d.area, rent: d.rent, cat: d.cat, posted: h.posted, live: !h.rented && !h.hidden && h.ends > t, views: h.views, calls: h.calls }; }),
      visits: all('SELECT v.kind, v.n, v.at, h.data, u.name, u.mobile FROM visits v JOIN homes h ON h.id = v.home JOIN users u ON u.id = v.user WHERE h.owner = ? AND h.deleted IS NULL ORDER BY v.at DESC LIMIT 500', uid).map(({ data, ...v }) => ({ ...v, title: JSON.parse(data).title })),
    };
  },
  'GET /admin/api/users': (req, _, url) => {
    adminOf(req);
    const find = `%${(url.searchParams.get('q') ?? '').slice(0, 60)}%`;
    return all('SELECT u.id, u.name, u.mobile, u.blocked, u.created, u.seen, u.profile, u.plan_ends AS planEnds, (SELECT COUNT(*) FROM homes h WHERE h.owner = u.id AND h.deleted IS NULL) AS posts FROM users u WHERE u.name LIKE ? OR u.mobile LIKE ? ORDER BY u.created DESC LIMIT ?', find, find, most(url)).map(({ profile, ...r }) => ({ email: '', photo: '', role: '', ...JSON.parse(profile), ...r }));
  },
  'POST /admin/api/users/:id': async (req, uid) => {
    const a = adminOf(req), j = await body(req), u = userOr404(uid);
    if (j.action === 'block') {
      run('UPDATE users SET blocked = 1 WHERE id = ?', uid);
      run("DELETE FROM sessions WHERE kind = 'user' AND owner = ?", uid);
      if (j.phones === true) run('INSERT OR IGNORE INTO blocked_devices SELECT id, user, ? FROM devices WHERE user = ?', Date.now(), uid);
      log(a, `Blocked ${u.name}${j.phones === true ? ' and their phones' : ''}`);
    } else if (j.action === 'plan') {
      const plan = plansNow().find((p) => p.id === j.plan);
      if (!plan) throw new Bad(400, 'Choose a plan.');
      tx(() => startPlan(uid, plan, null, j.paid === true ? 'manual' : 'gift'));
      log(a, `Gave ${u.name} the ${plan.name} plan`);
    } else if (j.action === 'unplan') {
      tx(() => stopPlan(uid));
      log(a, `Stopped the plan of ${u.name}`);
    } else if (j.action === 'unblock') {
      run('UPDATE users SET blocked = 0 WHERE id = ?', uid);
      run('DELETE FROM blocked_devices WHERE id IN (SELECT id FROM devices WHERE user = ?)', uid);
      log(a, `Unblocked ${u.name}`);
    } else if (j.action === 'reset') {
      const p = randomBytes(6).toString('base64url');
      run('UPDATE users SET pass = ? WHERE id = ?', await hashPass(p), uid);
      run("DELETE FROM sessions WHERE kind = 'user' AND owner = ?", uid);
      log(a, `Reset the password of ${u.name}`);
      return { password: p };
    } else if (j.action === 'allow') {
      run('DELETE FROM publishes WHERE user = ?', uid);
      log(a, `Gave ${u.name} a fresh set of posts`);
    } else throw new Bad(400, 'Bad request.');
    return { ok: true };
  },
  'GET /admin/api/plans': (req) => (adminOf(req), { plans: plansNow(), list: all("SELECT p.*, u.name, u.mobile FROM plans p JOIN users u ON u.id = p.user ORDER BY p.state = 'asked' DESC, p.id DESC LIMIT 300") }),
  'POST /admin/api/plans/:id': async (req, pid) => {
    const a = adminOf(req), j = await body(req);
    return tx(() => {
      const r = one("SELECT p.*, u.name FROM plans p JOIN users u ON u.id = p.user WHERE p.id = ? AND p.state = 'asked'", Number(pid));
      if (!r) throw new Bad(404, 'That request is already done.');
      // As it was when they asked, also if the price has changed since.
      const plan = { ...PLANS.find((p) => p.id === r.plan), days: r.days };
      if (j.action === 'start') startPlan(r.user, plan, r.id);
      else if (j.action === 'refuse') run("UPDATE plans SET state = 'no' WHERE id = ?", r.id);
      else throw new Bad(400, 'Bad request.');
      log(a, `${j.action === 'start' ? 'Started' : 'Refused'} the ${plan.name} plan of ${r.name}`);
      return { ok: true };
    });
  },
  'GET /admin/api/reports': (req) => {
    adminOf(req);
    return all('SELECT r.id, r.home, r.reason, r.at, r.done, h.data, h.hidden, h.deleted, u.name AS byName, u.mobile AS byMobile FROM reports r LEFT JOIN homes h ON h.id = r.home LEFT JOIN users u ON u.id = r.user ORDER BY r.done, r.at DESC LIMIT 200')
      .map(({ data, deleted, ...r }) => ({ ...r, title: data ? JSON.parse(data).title : 'Deleted post', gone: !data || !!deleted }));
  },
  'POST /admin/api/reports/:id': (req, rid) => {
    const a = adminOf(req);
    run('UPDATE reports SET done = 1 WHERE id = ?', Number(rid));
    log(a, 'Closed a report');
    return { ok: true };
  },
  'GET /admin/api/settings': (req) => (adminOf(req), settings()),
  'PUT /admin/api/settings': async (req) => {
    const a = adminOf(req), j = await body(req);
    const s = {
      postDays: whole(j.postDays, 'Days a post stays up', 1, 60), freePosts: whole(j.freePosts, 'Free posts', 1, 100), freeRooms: whole(j.freeRooms, 'Free hostel rooms', 1, 300), examples: j.examples === true, signups: j.signups === true,
      notice: text(j.notice ?? '', 'Notice', 0, 200), supportPhone: j.supportPhone ? mobileOf(j.supportPhone) : '',
      upi: text(j.upi ?? '', 'UPI ID', 0, 60), upiName: text(j.upiName ?? '', 'Name on the UPI ID', 0, 50), payLink: text(j.payLink ?? '', 'Payment link', 0, 300),
    };
    if (s.payLink && !/^https:\/\/[^\s"'<>]+$/.test(s.payLink)) throw new Bad(400, 'The payment link starts with https://');
    if (s.upi && !/^[\w.-]{2,}@[A-Za-z][\w]+$/.test(s.upi)) throw new Bad(400, 'That UPI ID is not right. It looks like name@bank.');
    for (const [k, v] of Object.entries(s)) run('INSERT INTO settings VALUES (?, ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v', k, JSON.stringify(v));
    log(a, 'Changed the settings');
    return s;
  },
  // Money that came in. Gifts and test payments are left out, refunds are taken off. Days are Indian days.
  'GET /admin/api/money': (req, _, url) => {
    adminOf(req);
    const span = [7, 30, 90, 365].includes(Number(url.searchParams.get('days'))) ? Number(url.searchParams.get('days')) : 30, IST = 5.5 * 36e5, dayOf = (t) => Math.floor((t + IST) / DAY), today = dayOf(Date.now()), from = (today - span + 1) * DAY - IST;
    const got = all("SELECT p.user, p.plan, p.source, p.on_at, p.price - COALESCE(o.refunded, 0) AS net, u.name, u.mobile FROM plans p JOIN users u ON u.id = p.user LEFT JOIN orders o ON o.id = p.ord WHERE p.on_at IS NOT NULL AND p.source IN ('online', 'manual')");
    const sum = (l) => l.reduce((n, x) => n + x.net, 0), now = got.filter((x) => x.on_at >= from), before = got.filter((x) => x.on_at >= from - span * DAY && x.on_at < from);
    const days = Array.from({ length: span }, (_, i) => ({ day: new Date((today - span + 1 + i) * DAY).toISOString().slice(0, 10), sum: 0, count: 0 }));
    for (const x of now) { const d = days[dayOf(x.on_at) - today + span - 1]; d.sum += x.net; d.count++; }
    const payers = new Map();
    for (const x of got) { const p = payers.get(x.user) ?? { id: x.user, name: x.name, mobile: x.mobile, sum: 0, count: 0 }; p.sum += x.net; p.count++; payers.set(x.user, p); }
    const states = Object.fromEntries(all('SELECT state, COUNT(*) AS n FROM orders WHERE test = 0 AND at >= ? GROUP BY state', from).map((r) => [r.state, r.n]));
    return {
      span, sum: sum(now), before: sum(before), today: days.at(-1).sum, all: sum(got), count: now.length, active: n('SELECT COUNT(*) FROM users WHERE plan_ends > ?', Date.now()), days, states,
      plans: PLANS.map((p) => { const l = now.filter((x) => x.plan === p.id); return { title: p.title, count: l.length, sum: sum(l) }; }), payers: [...payers.values()].sort((a, b) => b.sum - a.sum).slice(0, 10),
      orders: all('SELECT o.*, u.name, u.mobile FROM orders o JOIN users u ON u.id = o.user ORDER BY o.at DESC LIMIT 200').map((o) => ({ ...orderView(o), user: o.user, name: o.name, mobile: o.mobile, test: !!o.test, payment: o.payment })),
    };
  },
  'GET /admin/api/orders/:id': (req, oid) => (adminOf(req), { ...orderView(orderOr404(oid)), events: all('SELECT what, note, at FROM order_events WHERE ord = ? ORDER BY id', oid) }),
  // For money sent back in the payment company's own dashboard, when it does not tell us itself.
  'POST /admin/api/orders/:id': async (req, oid) => {
    const a = adminOf(req), o = orderOr404(oid);
    if ((await body(req)).action !== 'refunded' || o.state !== 'paid') throw new Bad(400, 'Only a paid payment can be marked as returned.');
    giveBack(o, o.price);
    log(a, `Marked a payment of ₹${o.price} as returned`);
    return { ok: true };
  },
  // The secrets go in and never come out again.
  'GET /admin/api/pay': (req) => { adminOf(req); const k = payKeys.get(); return { mode: !k ? 'off' : isTest(k) ? 'test' : 'live', gate: k?.gate ?? 'razorpay', keyId: k?.keyId ?? '', hasHook: !!k?.hook, tester: k?.tester ?? '', gates: Object.values(GATES).map(({ id, name, labels, news }) => ({ id, name, labels, news })) }; },
  'PUT /admin/api/pay': async (req) => {
    const a = adminOf(req), j = await body(req), old = payKeys.get();
    limit(`apay:${a.id}`, 10, 9e5);
    if (!(await checkPass(String(j.password ?? ''), a.pass))) throw new Bad(400, 'Your dashboard password is wrong.');
    if (j.off === true) { payKeys.set(null); log(a, 'Turned online payment off'); return { ok: true }; }
    const gate = GATES[pick(j.gate, 'Payment company', Object.keys(GATES))], name = gate.labels, keyId = text(j.keyId, name.keyId, 6, 100), same = old?.gate === gate.id && old.keyId === keyId;
    const k = { gate: gate.id, keyId, mode: j.mode === 'live' ? 'live' : 'test', secret: j.secret ? text(j.secret, name.secret, 8, 200) : same ? old.secret : '', hook: !name.hook ? '' : j.hook ? text(j.hook, name.hook, 8, 100) : same ? old.hook : '', tester: j.tester ? mobileOf(j.tester) : '' };
    if (!k.secret) throw new Bad(400, `Enter the ${name.secret.toLowerCase()} too.`);
    try { await gate.check(k); } catch (e) { if (!(e instanceof PayError)) throw e; throw new Bad(400, [401, 403].includes(e.status) ? `${gate.name} does not accept these keys. Check both, and whether they are test or live keys.` : `${gate.name}: ${e.message}`); }
    if (isTest(k) && !k.tester) throw new Bad(400, 'With test keys, enter the mobile number of your own account in the app. Only that account can use them.');
    payKeys.set(k);
    log(a, `Set up online payment with ${gate.name}, ${isTest(k) ? 'test' : 'live'} keys`);
    return { ok: true };
  },
  'GET /admin/api/banners': (req) => (adminOf(req), all('SELECT * FROM banners ORDER BY sort, id DESC')),
  'POST /admin/api/banners': async (req) => {
    const a = adminOf(req), b = bannerOf(await body(req));
    run(`INSERT INTO banners(${Object.keys(b)}) VALUES (${Object.keys(b).map(() => '?')})`, ...Object.values(b));
    log(a, `Added the ${b.kind} “${b.title}”`);
    return { ok: true };
  },
  'PUT /admin/api/banners/:id': async (req, bid) => {
    const a = adminOf(req), old = one('SELECT * FROM banners WHERE id = ?', Number(bid));
    if (!old) throw new Bad(404, 'That banner is gone.');
    const b = bannerOf({ ...old, ...(await body(req)) });
    run(`UPDATE banners SET ${Object.keys(b).map((k) => `${k} = ?`)} WHERE id = ?`, ...Object.values(b), old.id);
    log(a, `Changed the ${b.kind} “${b.title}”`);
    return { ok: true };
  },
  'DELETE /admin/api/banners/:id': (req, bid) => {
    const a = adminOf(req), old = one('SELECT * FROM banners WHERE id = ?', Number(bid));
    if (old) { run('DELETE FROM banners WHERE id = ?', old.id); log(a, `Deleted the ${old.kind} “${old.title}”`); }
    return { ok: true };
  },
  'POST /admin/api/photos': async (req) => { adminOf(req); return { id: savePhoto(await read(req, 8e6), 'team') }; },
  'PUT /admin/api/plans': async (req) => {
    const a = adminOf(req), j = await body(req), out = {};
    for (const p of PLANS) {
      const x = j[p.id] ?? {};
      out[p.id] = { price: whole(x.price, `Price of ${p.title}`, 1, 99999), was: whole(x.was, `Regular price of ${p.title}`, 0, 99999), posts: whole(x.posts, `Posts in ${p.title}`, 1, 1000), rooms: whole(x.rooms, `Rooms in ${p.title}`, 1, 3000) };
    }
    run('INSERT INTO settings VALUES (?, ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v', 'planEdits', JSON.stringify(out));
    log(a, 'Changed the plans');
    return plansNow();
  },
  'GET /admin/api/releases': (req) => (adminOf(req), all('SELECT * FROM releases ORDER BY build DESC').map(releaseView)),
  'POST /admin/api/releases': async (req, _, url) => {
    const a = adminOf(req), p = url.searchParams, tmp = join(DATA, 'apk', `${id()}.part`), max = 150e6;
    try {
      await new Promise((ok, no) => {
        let size = 0;
        const out = createWriteStream(tmp);
        req.on('data', (d) => (size += d.length) > max && (no(new Bad(413, 'That file is too big.')), req.destroy()));
        req.on('error', no);
        out.on('error', no).on('finish', ok);
        req.pipe(out);
      });
      const r = addRelease(tmp, { version: p.get('version'), build: Number(p.get('build')), notes: p.get('notes') ?? '', required: p.get('required') === '1' });
      log(a, `Published version ${r.version}`);
      return r;
    } finally { rmSync(tmp, { force: true }); }
  },
  'POST /admin/api/releases/:id': async (req, build) => {
    const a = adminOf(req), j = await body(req), r = one('SELECT * FROM releases WHERE build = ?', Number(build));
    if (!r) throw new Bad(404, 'That version is gone.');
    if (typeof j.required === 'boolean') run('UPDATE releases SET required = ? WHERE build = ?', j.required ? 1 : 0, r.build);
    if (typeof j.notes === 'string') run('UPDATE releases SET notes = ? WHERE build = ?', text(j.notes, 'Notes', 0, 1000), r.build);
    if (j.remove === true) {
      run('DELETE FROM releases WHERE build = ?', r.build);
      rmSync(join(DATA, 'apk', `${r.build}.apk`), { force: true });
    }
    log(a, `${j.remove ? 'Removed' : 'Changed'} version ${r.version}`);
    return { ok: true };
  },
};

// ---- files ----

const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.webp': 'image/webp', '.png': 'image/png', '.jpg': 'image/jpeg', '.ttf': 'font/ttf', '.svg': 'image/svg+xml', '.webmanifest': 'application/manifest+json' };
function send(req, res, file, headers = {}) {
  let st;
  try { st = statSync(file); } catch { return false; }
  if (!st.isFile()) return false;
  const h = { 'Content-Type': TYPES[extname(file)] ?? 'application/octet-stream', 'Accept-Ranges': 'bytes', ...headers };
  // Phones resume broken downloads with ranges.
  const m = /^bytes=(\d+)-(\d*)$/.exec(req.headers.range ?? '');
  if (m) {
    const from = Number(m[1]), to = m[2] ? Math.min(Number(m[2]), st.size - 1) : st.size - 1;
    if (from > to) return res.writeHead(416, { 'Content-Range': `bytes */${st.size}` }).end(), true;
    res.writeHead(206, { ...h, 'Content-Length': to - from + 1, 'Content-Range': `bytes ${from}-${to}/${st.size}` });
    req.method === 'HEAD' ? res.end() : createReadStream(file, { start: from, end: to }).on('error', () => res.destroy()).pipe(res);
    return true;
  }
  res.writeHead(200, { ...h, 'Content-Length': st.size });
  req.method === 'HEAD' ? res.end() : createReadStream(file).on('error', () => res.destroy()).pipe(res);
  return true;
}
/** The payment page also loads the checkout of the payment companies, and nothing else does. */
const HOSTS = Object.values(GATES).flatMap((g) => g.hosts).join(' ');
const PAY_CSP = `default-src 'self'; img-src 'self' data: ${HOSTS}; style-src 'self' 'unsafe-inline' ${HOSTS}; font-src 'self' ${HOSTS}; script-src 'self' ${HOSTS}; frame-src ${HOSTS}; connect-src 'self' ${HOSTS}; form-action 'self' ${HOSTS}; object-src 'none'; base-uri 'none'; frame-ancestors 'none'`;
const CSP = "default-src 'self'; img-src 'self' data: blob: https://tile.openstreetmap.org; style-src 'self' 'unsafe-inline'; script-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'";

function files(req, res, path) {
  if (path === '/download' || path === '/hyderabadi-rentals.apk') {
    const r = latest();
    if (!r) return false;
    if (req.method === 'GET' && !/^bytes=[1-9]/.test(req.headers.range ?? '')) bump('downloads');
    return send(req, res, join(DATA, 'apk', `${r.build}.apk`), { 'Content-Type': 'application/vnd.android.package-archive', 'Content-Disposition': `attachment; filename="hyderabadi-rentals-${r.version}.apk"`, 'Cache-Control': 'no-cache' });
  }
  const photo = /^\/photos\/([\w-]+\.(?:jpg|png|webp))$/.exec(path);
  if (photo) return send(req, res, join(DATA, 'photos', photo[1]), { 'Cache-Control': 'public, max-age=31536000, immutable' });
  if (/^\/pay\/[\w-]{20,}$/.test(path)) return send(req, res, join(HERE, 'public', 'pay.html'), { 'Cache-Control': 'no-store', 'Content-Security-Policy': PAY_CSP, 'Referrer-Policy': 'no-referrer', 'X-Robots-Tag': 'noindex' });
  const page = { '/': 'index.html', '/admin': 'admin.html', '/admin/': 'admin.html', '/policies': 'policies.html' }[path];
  if (!page && !path.startsWith('/static/')) return false;
  const file = normalize(join(HERE, 'public', page ?? path.slice(8)));
  if (!file.startsWith(join(HERE, 'public'))) return false;
  return send(req, res, file, { 'Cache-Control': 'no-cache', 'Content-Security-Policy': CSP, ...(page === 'admin.html' ? { 'X-Robots-Tag': 'noindex' } : {}) });
}

// ---- web server ----

const routes = Object.entries({ ...api, ...admin }).map(([k, f]) => {
  const [method, path] = k.split(' ');
  return { method, re: new RegExp(`^${path.replace(':id', '([\\w-]+)')}$`), f };
});

export const server = createServer(async (req, res) => {
  const json = (status, data) => {
    if (res.headersSent) return res.destroy();
    const b = Buffer.from(JSON.stringify(data));
    res.writeHead(status, { 'Content-Type': 'application/json', 'Content-Length': b.length, 'Cache-Control': 'no-store' }).end(b);
  };
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  try {
    const url = new URL(req.url, 'http://x'), path = url.pathname;
    if (path === '/health') return json(200, { ok: !!one('SELECT 1 AS ok') });
    for (const r of routes) {
      const m = r.method === req.method && r.re.exec(path);
      if (m) return json(200, await r.f(req, m[1], url));
    }
    if (['GET', 'HEAD'].includes(req.method) && files(req, res, path)) return;
    json(404, { error: 'Not found.' });
  } catch (e) {
    if (!(e instanceof Bad)) console.error(new Date().toISOString(), req.method, req.url.split('?')[0], e);
    json(e instanceof Bad ? e.status : 500, { error: e instanceof Bad ? e.message : 'Something went wrong. Try again.' });
  }
});

// ---- upkeep ----

/** Clears old posts and unused photos, forgets old sessions, and keeps seven daily backups. */
export function upkeep() {
  const t = Date.now();
  run('DELETE FROM homes WHERE deleted < ? OR ends < ?', t - 30 * DAY, t - 60 * DAY);
  run('DELETE FROM publishes WHERE at < ? AND (home IS NULL OR home NOT IN (SELECT id FROM homes))', t - 90 * DAY);
  run('DELETE FROM visits WHERE home NOT IN (SELECT id FROM homes)');
  run("DELETE FROM sessions WHERE (kind = 'admin' AND seen < ?) OR seen < ?", t - ADMIN_STAY, t - 180 * DAY);
  const used = new Set([...all('SELECT data FROM homes').flatMap((r) => JSON.parse(r.data).photos), ...all('SELECT profile FROM users').map((r) => JSON.parse(r.profile).photo), ...all('SELECT photo FROM banners').map((r) => r.photo)]);
  for (const p of all('SELECT id FROM photos WHERE at < ?', t - DAY)) {
    if (used.has(p.id)) continue;
    rmSync(join(DATA, 'photos', p.id), { force: true });
    run('DELETE FROM photos WHERE id = ?', p.id);
  }
  run('DELETE FROM order_events WHERE at < ?', t - 730 * DAY);
  for (const [k, l] of hits) if (t - l.at(-1) > DAY) hits.delete(k);
  const dir = join(DATA, 'backups'), file = join(dir, `${new Date(t).toISOString().slice(0, 10)}.db`);
  if (!existsSync(file)) db.exec(`VACUUM INTO '${file.replaceAll("'", "''")}'`);
  for (const old of readdirSync(dir).filter((f) => f.endsWith('.db')).sort().slice(0, -7)) rmSync(join(dir, old));
}

if (process.argv[2] === 'release') {
  // node server.mjs release <file.apk> <version> <build> <notes> [required]
  const [file, version, build, notes, must] = process.argv.slice(3);
  console.log(addRelease(file, { version, build: Number(build), notes, required: must === 'required' }));
} else if (process.argv[1] === fileURLToPath(import.meta.url)) {
  upkeep();
  setInterval(() => catchUp().catch((e) => console.error('catchUp', e)), 3e5);
  setInterval(() => { try { upkeep(); } catch (e) { console.error('upkeep', e); } }, 36e5);
  server.listen(Number(process.env.PORT || 4020), () => console.log('Hyderabadi Rentals server is up'));
  for (const s of ['SIGTERM', 'SIGINT']) process.on(s, () => { server.close(() => (db.close(), process.exit(0))); server.closeIdleConnections(); setTimeout(() => process.exit(0), 8000).unref(); });
}
export { db, DATA, catchUp };
