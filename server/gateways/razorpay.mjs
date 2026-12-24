// https://razorpay.com/docs/api/orders/create  Amounts are in paise.
import { ask, PayError, signedBy } from './call.mjs';

const BASE = process.env.RAZORPAY_URL || 'https://api.razorpay.com';
const call = (k, method, path, body) => ask(`${BASE}/v1/${path}`, { method, body, headers: { Authorization: `Basic ${Buffer.from(`${k.keyId}:${k.secret}`).toString('base64')}` }, why: (j) => j?.error?.description });

export default {
  id: 'razorpay', name: 'Razorpay',
  labels: { keyId: 'Key ID', secret: 'Key secret', hook: 'Webhook secret' },
  hosts: ['https://*.razorpay.com'],
  news: 'payment.captured, payment.failed, order.paid and refund.processed',
  modeOf: (k) => (k.keyId.startsWith('rzp_live_') ? 'live' : 'test'),
  async check(k) {
    if (!/^rzp_(test|live)_\w+$/.test(k.keyId)) throw new PayError(400, 'The key ID starts with rzp_live_ or rzp_test_.');
    await call(k, 'GET', 'orders?count=1');
  },
  async create(k, o) { return { ref: (await call(k, 'POST', 'orders', { amount: o.price * 100, currency: 'INR', receipt: o.id, notes: { plan: o.note } })).id }; },
  async find(k, o) {
    const right = (p) => p.order_id === o.ref && p.amount === o.price * 100 && p.currency === 'INR', list = async () => (await call(k, 'GET', `orders/${o.ref}/payments`)).items ?? [];
    let l = await list();
    const held = l.find((p) => p.status === 'authorized' && right(p));
    // Money that is only held is taken now. 400 means that it was taken a moment ago.
    if (held && !l.some((p) => p.status === 'captured')) {
      try { await call(k, 'POST', `payments/${held.id}/capture`, { amount: held.amount, currency: 'INR' }); } catch (e) { if (e.status !== 400) throw e; }
      l = await list();
    }
    const p = l.find((x) => x.status === 'captured' && right(x));
    return p ? { id: p.id, method: p.method } : null;
  },
  page: (k, o) => ({ key: k.keyId, order: o.ref }),
  hook(k, headers, raw) {
    if (!k.hook || !signedBy(k.hook, raw, headers['x-razorpay-signature'])) throw new PayError(400, 'Bad signature.');
    const j = JSON.parse(raw.toString()), p = j.payload?.payment?.entity;
    if (!p?.order_id) return null;
    if (['payment.captured', 'payment.authorized', 'order.paid'].includes(j.event)) return { ref: p.order_id, what: 'paid' };
    if (j.event === 'payment.failed') return { ref: p.order_id, what: 'failed', note: p.error_description };
    if (j.event === 'refund.processed') return { ref: p.order_id, what: 'refund', payment: p.id, back: Math.floor((p.amount_refunded ?? 0) / 100) };
    return null;
  },
};
