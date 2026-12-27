await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
const nodes = () => evalJs(`(() => {
  return [...document.querySelectorAll('flt-semantics')].map(e => {
    const r = e.getBoundingClientRect();
    return {
      role: e.getAttribute('role') || '',
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 70),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 50),
      x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2),
      w: Math.round(r.width), h: Math.round(r.height),
    };
  }).filter(n => n.w > 0 && n.h > 0 && (n.role === 'button' || n.role === 'tab' || n.role === 'textbox' || n.role === 'slider' || n.label));
})()`);
const tapNode = async (needle, opts = {}) => {
  const all = await nodes();
  const cands = all.filter(n => (n.label + ' ' + n.text).includes(needle) && n.w > 4 && n.h > 4 && Math.abs(n.x - 195) < 400 && Math.abs(n.y - 422) < 1100);
  // prefer button/tab roles, then smallest area
  cands.sort((a, b) => {
    const pa = (a.role === 'button' || a.role === 'tab') ? 0 : 1;
    const pb = (b.role === 'button' || b.role === 'tab') ? 0 : 1;
    if (pa !== pb) return pa - pb;
    return a.w * a.h - b.w * b.h;
  });
  if (!cands.length) return { ok: false, needle };
  const n = cands[0];
  if (opts.dump) return { ok: true, cands: cands.slice(0, 6) };
  await click(n.x, n.y);
  return { ok: true, role: n.role, label: n.label, x: n.x, y: n.y };
};

await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(6000);
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1200);
const r1 = await tapNode('ДАЛЕЕ');
await sleep(2000);
const charNodes = (await nodes()).filter(n => n.role === 'button' || n.role === 'tab' || n.label.includes('ФИНАНС') || n.label.includes('НАЧАТЬ'));
await shot('v06_02_char.png');
return { r1, charNodes: charNodes.slice(0, 40) };
