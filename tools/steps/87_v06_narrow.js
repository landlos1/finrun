await send('Emulation.setDeviceMetricsOverride', { width: 320, height: 640, deviceScaleFactor: 2, mobile: true });
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
const wheel = async (dy, x = 160, y = 340) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseWheel', x, y, deltaX: 0, deltaY: dy });
};
const nodes = () => evalJs(`(() => {
  return [...document.querySelectorAll('flt-semantics')].map(e => {
    const r = e.getBoundingClientRect();
    return {
      role: e.getAttribute('role') || '',
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 100),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 120),
      x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2),
      w: Math.round(r.width), h: Math.round(r.height),
    };
  }).filter(n => n.w > 0 && n.h > 0);
})()`);
const tapNode = async (needle, opts = {}) => {
  const all = await nodes();
  const W = opts.W ?? 320;
  const cands = all.filter(n => {
    const t = (n.label + ' ' + n.text);
    const ok = opts.exact ? (n.text === needle || n.label === needle) : t.includes(needle);
    return ok && n.w > 4 && n.h > 4 && n.x > -30 && n.x < W + 30;
  });
  if (opts.bottom) cands.sort((a, b) => b.y - a.y);
  else cands.sort((a, b) => {
    const pa = (a.role === 'button' || a.role === 'tab') ? 0 : 1;
    const pb = (b.role === 'button' || b.role === 'tab') ? 0 : 1;
    if (pa !== pb) return pa - pb;
    return a.w * a.h - b.w * b.h;
  });
  if (!cands.length) return { ok: false, needle };
  const n = cands[0];
  await click(n.x, n.y);
  return { ok: true, role: n.role, t: (n.text || n.label).slice(0, 50), x: n.x, y: n.y, w: n.w, h: n.h };
};
const brief = async () => (await nodes())
  .filter(n => ['button'].includes(n.role))
  .map(n => `${(n.text || n.label).slice(0, 45)}@${n.x},${n.y} ${n.w}x${n.h}`);

await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(6000);
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1200);
const out = {};
out.next = await tapNode('ДАЛЕЕ', { bottom: true }); await sleep(1800);
out.start = await tapNode('НАЧАТЬ ИГРУ', { bottom: true }); await sleep(4000);
await shot('v06_40_narrow_board.png');
out.tabs = (await brief()).filter(x => x.includes('@') && parseInt(x.split('@')[1].split(',')[1]) > 540);
out.market = await tapNode('РЫНОК', { bottom: true }); await sleep(1500);
await shot('v06_41_narrow_market.png');

out.openCatalog = await tapNode('КУПИТЬ БИЗНЕС'); await sleep(1200);
await shot('v06_42_narrow_catalog.png');
out.catalogBtns = await brief();
await wheel(700, 160, 380); await sleep(600);
await shot('v06_43_narrow_catalog_scrolled.png');
out.close = await tapNode('ЗАКРЫТЬ'); await sleep(900);
out.openLoan = await tapNode('КРЕДИТ В БАНКЕ'); await sleep(1200);
await shot('v06_44_narrow_loan.png');
out.loanBtns = (await nodes()).filter(n => ['button'].includes(n.role)).map(n => `${(n.text || n.label).slice(0, 45)}@${n.x},${n.y} ${n.w}x${n.h}`);
return out;
