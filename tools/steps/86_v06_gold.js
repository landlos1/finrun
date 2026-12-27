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
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 100),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 120),
      x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2),
      w: Math.round(r.width), h: Math.round(r.height),
    };
  }).filter(n => n.w > 0 && n.h > 0);
})()`);
const tapNode = async (needle, opts = {}) => {
  const all = await nodes();
  const minY = opts.minY ?? -100, maxY = opts.maxY ?? 1000;
  const cands = all.filter(n => {
    const t = (n.label + ' ' + n.text);
    const ok = opts.exact ? (n.text === needle || n.label === needle) : t.includes(needle);
    return ok && n.w > 4 && n.h > 4 && n.x > -30 && n.x < 420 && n.y > minY && n.y < maxY;
  });
  cands.sort((a, b) => {
    const pa = (a.role === 'button' || a.role === 'tab' || a.role === 'slider') ? 0 : 1;
    const pb = (b.role === 'button' || b.role === 'tab' || b.role === 'slider') ? 0 : 1;
    if (pa !== pb) return pa - pb;
    return a.w * a.h - b.w * b.h;
  });
  if (!cands.length) return { ok: false, needle };
  const n = cands[0];
  await click(n.x, n.y);
  return { ok: true, role: n.role, t: (n.text || n.label).slice(0, 70), x: n.x, y: n.y };
};
const tapStart = async (prefix) => {
  const n = (await nodes()).find(x => (x.text || x.label).startsWith(prefix));
  if (!n) return { ok: false, prefix };
  await click(n.x, n.y);
  return { ok: true, t: n.text.slice(0, 60), x: n.x, y: n.y };
};
const out = {};
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(6000);
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1200);
await tapNode('ДАЛЕЕ'); await sleep(1800);
await tapNode('НАЧАТЬ ИГРУ'); await sleep(4000);
await tapNode('РЫНОК', { minY: 790 }); await sleep(1500);

// Акции: проверка сводки после исправления DealRow.
out.stock = await tapNode('КУПИТЬ АКЦИИ'); await sleep(1200);
await tapNode('+', { exact: true }); await sleep(600);
await shot('v06_14b_stock_buy_plus.png');
await tapNode('ЗАКРЫТЬ'); await sleep(900);

// Золото: покупка.
out.goldOpen = await tapNode('КУПИТЬ ЗОЛОТО'); await sleep(1200);
await shot('v06_30_gold_buy.png');
await tapNode('+', { exact: true }); await sleep(500);
await tapNode('+', { exact: true }); await sleep(500);
await shot('v06_31_gold_buy_plus.png');
out.goldBuyBtn = await tapStart('КУПИТЬ ЗА'); await sleep(1400);
await shot('v06_32_market_gold.png');

// Золото: продажа.
out.goldSellOpen = await tapNode('ПРОДАТЬ ЗОЛОТО'); await sleep(1200);
await shot('v06_33_gold_sell.png');
out.goldSellBtn = await tapStart('ПРОДАТЬ ЗА'); await sleep(1400);
await shot('v06_34_market_after_sell.png');
return out;
