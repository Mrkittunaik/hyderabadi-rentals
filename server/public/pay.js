'use strict';
// The payment page. The payment company's own window takes the card or UPI; this page only opens it and says what happened.
const id = location.pathname.split('/')[2], box = document.getElementById('box');
const el = (tag, props = {}, ...kids) => { const [n, ...c] = tag.split('.'), e = document.createElement(n); if (c.length) e.className = c.join(' '); Object.assign(e, props); e.append(...kids.filter((k) => k != null && k !== false)); return e; };
const rs = (n) => `₹${n.toLocaleString('en-IN')}`;
async function call(path, body) {
  const r = await fetch(`/api/checkout/${id}${path}`, body ? { method: 'POST', body: JSON.stringify(body) } : {}), j = await r.json().catch(() => ({ error: 'The server did not answer.' }));
  if (!r.ok) throw new Error(j.error);
  return j;
}
const tell = (what, note = '') => call('/event', { what, note: String(note).slice(0, 200) }).catch(() => {});
const SHAPES = { ok: 'M5 13l5 5L20 7', bad: 'M6 6l12 12M18 6L6 18', wait: 'M12 6v6l4 3' };
function say(kind, title, text, ...btns) {
  const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'), p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
  s.setAttribute('viewBox', '0 0 24 24'); p.setAttribute('d', SHAPES[kind]); s.append(p);
  box.replaceChildren(el('div.say', {}, el(`div.mark.${kind}`, {}, s), el('h1', {}, title), el('p', {}, text), ...btns));
}
const back = () => el('a.btn', { href: 'hydrentals://pay' }, 'Back to the app');
const again = (o) => el('button.btn', { type: 'button', onclick: () => pay(o) }, 'Try again');
const later = () => el('a.btn.ghost', { href: 'hydrentals://pay' }, 'Not now');

const paid = (o) => say('ok', 'Payment done', `${rs(o.price)} received. Your ${o.title} plan is on. Open the app to see it.`, back());
const waiting = () => { say('wait', 'Checking your payment', 'This can take a minute with UPI. You can go back to the app; the plan starts by itself.', back()); watch(); };
/** Asks again for a few minutes, as some banks answer late. */
let timer;
function watch(n = 0) {
  clearTimeout(timer);
  timer = setTimeout(async () => { const o = await call('').catch(() => null); if (o?.state === 'paid') paid(o); else if (n < 60) watch(n + 1); }, 4000);
}

/** Loads the window of the payment company that this order belongs to. */
const load = (src) => new Promise((ok, no) => { const s = document.createElement('script'); s.src = src; s.onload = ok; s.onerror = () => { s.remove(); no(new Error('load')); }; document.head.append(s); });
let ready;
const prepare = (o) => (ready ??= (window.gate ? Promise.resolve() : load(`/static/gates/${o.gate}.js`)).then(() => load(window.gate.src)).catch((e) => { ready = null; throw e; }));

async function pay(o) {
  clearTimeout(timer);
  let over = false, why = '';
  try {
    await prepare(o);
    tell('open');
    await window.gate.open(o, {
      done: async () => {
        over = true;
        say('wait', 'Checking your payment', 'One moment.');
        try { const n = await call('/done', {}); n.state === 'paid' ? paid(n) : waiting(); } catch { waiting(); }
      },
      failed: (t) => { why = t || 'The bank said no.'; tell('failed', why); },
      closed: async () => {
        if (over) return;
        // A UPI payment may have gone through just as the window closed.
        const n = await call('/done', {}).catch(() => null);
        if (n?.state === 'paid') return paid(n);
        await tell(why ? 'failed' : 'closed', why);
        why ? say('bad', 'Payment failed', `${why} If money left your account, it comes back by itself or your plan starts.`, again(o), later()) : say('wait', 'Payment cancelled', 'You closed it before paying. Nothing was charged.', again(o), later());
        watch(50);
      },
    });
  } catch {
    say('bad', 'Payment did not open', 'Check your internet and try again. Nothing was charged.', again(o), later());
  }
}

(async () => {
  let o;
  try { o = await call(''); } catch (e) { return say('bad', 'Payment not found', e.message, later()); }
  document.getElementById('by').textContent = `Paid through ${o.gateName}.`;
  if (o.state === 'paid') return paid(o);
  prepare(o).catch(() => {});
  if (o.state === 'refunded') return say('ok', 'Money returned', `${rs(o.refunded)} was sent back to you.`, back());
  const row = (k, v) => el('div', {}, el('span.sub', {}, k), el('b', {}, v));
  box.replaceChildren(...[
    o.test && el('p.test', {}, 'Test payment. No real money moves.'),
    el('div.bill', {}, el('div.name', {}, `${o.title} plan`), el('div.price', {}, rs(o.price)), el('p', {}, `One payment for ${o.days} days. It never renews by itself.`)),
    el('div.rows', {}, row('For', `${o.name}, +91 ${o.mobile}`), row('To pay', rs(o.price))),
    el('ul.ways', {}, ...['UPI', 'Cards', 'Banks', 'Wallets'].map((t) => el('li', {}, t))),
    el('button.btn', { type: 'button', onclick: () => pay(o) }, `Pay ${rs(o.price)}`),
  ].filter(Boolean));
})();
