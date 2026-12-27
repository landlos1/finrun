await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
const wheel = async (dy, x = 195, y = 420) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseWheel', x, y, deltaX: 0, deltaY: dy });
};
const nodes = () => evalJs(`(() => {
  return [...document.querySelectorAll('flt-semantics')].map(e => {
    const r = e.getBoundingClientRect();
    return {
      role: e.getAttribute('role') || '',
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 80),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 90),
      x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2),
      w: Math.round(r.width), h: Math.round(r.height),
    };
  }).filter(n => n.w > 0 && n.h > 0);
})()`);
const tapNode = async (needle, opts = {}) => {
  const all = await nodes();
  const minY = opts.minY ?? -100, maxY = opts.maxY ?? 1000;
  const cands = all.filter(n => (n.label + ' ' + n.text).includes(needle) && n.w > 4 && n.h > 4 && n.x > -20 && n.x < 420 && n.y > minY && n.y < maxY);
  cands.sort((a, b) => {
    const pa = (a.role === 'button' || a.role === 'tab') ? 0 : 1;
    const pb = (b.role === 'button' || b.role === 'tab') ? 0 : 1;
    if (pa !== pb) return pa - pb;
    return a.w * a.h - b.w * b.h;
  });
  if (!cands.length) return { ok: false, needle };
  const n = cands[0];
  await click(n.x, n.y);
  return { ok: true, role: n.role, text: (n.text || n.label).slice(0, 50), x: n.x, y: n.y };
};

await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(6000);
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1200);
await tapNode('ДАЛЕЕ');
await sleep(1800);
await tapNode('РАСШИРЕННЫЕ ФИНАНСЫ');
await sleep(900);
await shot('v06_02_char_expanded.png');
await tapNode('НАЧАТЬ ИГРУ');
await sleep(3200);
await shot('v06_03_board.png');
const tabs = (await nodes()).filter(n => n.role === 'tab' || n.role === 'button').map(n => ({ role: n.role, t: (n.text || n.label).slice(0, 40), x: n.x, y: n.y, w: n.w, h: n.h })).slice(0, 30);
const market = await tapNode('РЫНОК');
await sleep(1800);
await shot('v06_04_market.png');
const marketNodes = (await nodes()).filter(n => n.role === 'button' || n.role === 'tab').map(n => ({ role: n.role, t: (n.text || n.label).slice(0, 70), x: n.x, y: n.y, w: n.w, h: n.h })).slice(0, 40);
return { tabs, market, marketNodes };
