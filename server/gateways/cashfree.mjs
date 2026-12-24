// https://www.cashfree.com/docs/api-reference/payments/latest/orders/create  Amounts are in rupees.
import { ask, PayError, signedBy } from './call.mjs';

const base = (k) => process.env.CASHFREE_URL || (k.mode === 'live' ? 'https://api.cashfree.com/pg' : 'https://sandbox.cashfree.com/pg');
const call = (k, method, path, body) => ask(`${base(k)}/${path}`, { method, body, headers: { 'x-client-id': k.keyId, 'x-client-secret': k.secret, 'x-api-version': '2025-01-01' }, why: (j) => j?.message });

export default {
  id: 'cashfree', name: 'Cashfree',
  labels: { keyId: 'App ID', secret: 'Secret key', hook: '' },
  hosts: ['https://*.cashfree.com'],
  news: 'success, failed and user dropped payments',
  // Its keys do not say which kind they are, so the person does.
  modeOf: (k) => (k.mode === 'live' ? 'live' : 'test'),
  async check(k) {
    // There is no order with this name: "not found" still means that the keys were accepted.
    try { await call(k, 'GET', 'orders/key-check'); } catch (e) { if (e.status !== 404) throw e; }
  },
  async create(k, o) {
    const r = await call(k, 'POST', 'orders', {
      order_id: o.id, order_amount: o.price, order_currency: 'INR', order_note: o.note,
      customer_details: { customer_id: o.user.replace(/[^A-Za-z0-9]/g, '').padEnd(3, '0'), customer_phone: o.mobile, customer_name: o.name }, order_meta: { return_url: o.back },
    });
    return { ref: r.order_id, session: r.payment_session_id };
  },
  async find(k, o) {
    const l = await call(k, 'GET', `orders/${o.ref}/payments`), p = (Array.isArray(l) ? l : []).find((x) => x.payment_status === 'SUCCESS' && x.is_captured !== false && x.order_id === o.ref && Number(x.payment_amount) >= o.price && x.payment_currency === 'INR');
    return p ? { id: String(p.cf_payment_id), method: { net_banking: 'netbanking', credit_card: 'card', debit_card: 'card' }[p.payment_group] ?? p.payment_group } : null;
  },
  page: (k, o) => ({ session: o.session, mode: k.mode === 'live' ? 'production' : 'sandbox' }),
  hook(k, headers, raw) {
    if (!signedBy(k.secret, Buffer.concat([Buffer.from(String(headers['x-webhook-timestamp'] ?? '')), raw]), headers['x-webhook-signature'], 'base64')) throw new PayError(400, 'Bad signature.');
    const j = JSON.parse(raw.toString()), ref = j.data?.order?.order_id;
    if (!ref) return null;
    if (j.type === 'PAYMENT_SUCCESS_WEBHOOK') return { ref, what: 'paid' };
    if (j.type === 'PAYMENT_FAILED_WEBHOOK') return { ref, what: 'failed', note: j.data.error_details?.error_description ?? j.data.payment?.payment_message };
    return null;
  },
};
