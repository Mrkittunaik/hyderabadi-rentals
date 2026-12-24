// Payment companies the server can use. To add one: write a file like razorpay.mjs here and one in public/gates, then list it below.
//
// Each has:
//   id, name          how it is called
//   labels            names of its keys, as its own dashboard calls them; hook is '' when it has no separate webhook secret
//   hosts             places its checkout loads from, for the payment page only
//   news              what to switch on for the webhook
//   modeOf(keys)      'test' or 'live'
//   check(keys)       throws when the keys are wrong
//   create(keys, o)   starts a payment of o.price rupees; gives { ref, session }
//   find(keys, o)     asks what really came in for an order; gives { id, method } only when the full amount is there, else null
//   page(keys, o)     what the payment page may know; never a secret
//   hook(keys, headers, raw)   reads a webhook; gives { ref, what: 'paid' | 'failed' | 'refund', note, payment, back } or null; throws when it is not signed right
import { existsSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { PayError } from './call.mjs';
import cashfree from './cashfree.mjs';
import razorpay from './razorpay.mjs';

export { PayError };
export const GATES = { razorpay, cashfree };

/** The keys live in a file only the server can read, never in the database or its backups. */
export function keyStore(file) {
  let now = existsSync(file) ? JSON.parse(readFileSync(file, 'utf8')) : null;
  return {
    get: () => now,
    set(v) {
      if (!v) { rmSync(file, { force: true }); now = null; return; }
      writeFileSync(`${file}.part`, JSON.stringify(v), { mode: 0o600 });
      renameSync(`${file}.part`, file);
      now = v;
    },
  };
}
