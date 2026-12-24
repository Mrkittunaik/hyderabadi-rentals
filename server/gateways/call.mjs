import { createHmac, timingSafeEqual } from 'node:crypto';

/** [status] is 0 when the company could not be reached. */
export class PayError extends Error { constructor(status, message) { super(message); this.status = status; } }
export async function ask(url, { method = 'GET', headers, body, why }) {
  let r, j;
  try {
    r = await fetch(url, { method, signal: AbortSignal.timeout(15e3), headers: { ...headers, ...(body ? { 'Content-Type': 'application/json' } : {}) }, body: body && JSON.stringify(body) });
    j = await r.json();
  } catch { throw new PayError(0, 'Could not reach the payment company.'); }
  if (!r.ok) throw new PayError(r.status, String(why(j) ?? 'The payment company said no.').slice(0, 200));
  return j;
}
/** True when [sign] is the HMAC-SHA256 of [text] made with [secret]. */
export function signedBy(secret, text, sign, form = 'hex') {
  const want = createHmac('sha256', secret).update(text).digest(), got = Buffer.from(String(sign ?? ''), form);
  return got.length === want.length && timingSafeEqual(got, want);
}
