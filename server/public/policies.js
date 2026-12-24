fetch('/api/config').then((r) => r.json()).then((c) => { if (c.supportPhone) document.getElementById('call').textContent = `Call or WhatsApp +91 ${c.supportPhone}.`; }).catch(() => {});
