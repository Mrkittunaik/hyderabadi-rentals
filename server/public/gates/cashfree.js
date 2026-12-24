'use strict';
window.gate = {
  src: 'https://sdk.cashfree.com/js/v3/cashfree.js',
  async open(o, on) {
    const r = await window.Cashfree({ mode: o.mode }).checkout({ paymentSessionId: o.session, redirectTarget: '_modal' });
    // Its window tells the same for a closed window and an error; the server knows which payments came in.
    if (r?.redirect) return;
    r?.paymentDetails ? on.done() : on.closed();
  },
};
