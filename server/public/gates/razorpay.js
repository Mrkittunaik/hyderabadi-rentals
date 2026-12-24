'use strict';
window.gate = {
  src: 'https://checkout.razorpay.com/v1/checkout.js',
  /** Opens the payment window. on.done() after a payment, on.failed(why) after a try that did not work, on.closed() when it closes. */
  open(o, on) {
    const rz = new window.Razorpay({
      key: o.key, amount: o.price * 100, currency: 'INR', order_id: o.order, name: 'Hyderabadi Rentals', description: `${o.title} plan`, image: `${location.origin}/static/logo.png`,
      prefill: { name: o.name, contact: `+91${o.mobile}` }, theme: { color: '#111111' }, handler: () => on.done(), modal: { confirm_close: true, ondismiss: () => on.closed() },
    });
    rz.on('payment.failed', (r) => on.failed(r?.error?.description));
    rz.open();
  },
};
