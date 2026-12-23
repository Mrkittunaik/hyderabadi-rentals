fetch('/api/config').then((r) => r.json()).then((c) => {
  document.getElementById('days').textContent = c.postDays;
  const r = c.release;
  if (!r) {
    document.getElementById('none').hidden = false;
    document.querySelectorAll('[data-get]').forEach((a) => a.removeAttribute('href'));
    return;
  }
  document.getElementById('meta').textContent = `Free. Version ${r.version}, ${Math.round(r.size / 1e6)} MB, for Android phones.`;
  if (r.notes) document.getElementById('notes').textContent = r.notes;
}).catch(() => {});
