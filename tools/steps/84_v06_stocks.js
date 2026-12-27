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
const brief = async () => (await nodes())
  .filter(n => ['button', 'slider'].includes(n.role) && n.y > 0 && n.y < 844)
  .map(n => `${n.role}:${(n.text || n.label).slice(0, 70)}@${n.x},${n.y}`);

await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(6000);
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1200);
await tapNode('ДАЛЕЕ'); await sleep(1600);
await tapNode('НАЧАТЬ ИГРУ'); await sleep(3000);
await tapNode('РЫНОК', { minY: 790 }); await sleep(1500);
const out = {};

// Акции: покупка.
out.stockOpen = await tapNode('КУПИТЬ АКЦИИ'); await sleep(1200);
await shot('v06_13_stock_buy.png');
out.stockDialog = await brief();
await tapNode('+', { exact: true }); await sleep(500);
await shot('v06_14_stock_buy_plus.png');
const buyStock = (await nodes()).find(n => (n.text || '').startsWith('КУПИТЬ ЗА'));
out.buyStock = buyStock ? buyStock.text.slice(0, 50) : null;
if (buyStock) { await click(buyStock.x, buyStock.y); await sleep(1500); }
await shot('v06_15_market_stock.png');

// Акции: продажа.
out.sellOpen = await tapNode('ПРОДАТЬ АКЦИИ'); await sleep(1200);
await shot('v06_16_stock_sell.png');
out.stockSellDialog = await brief();
const sellStock = (await nodes()).find(n => (n.text || '').startsWith('ПРОДАТЬ ЗА'));
out.sellStock = sellStock ? sellStock.text.slice(0, 50) : null;
if (sellStock) { await click(sellStock.x, sellStock.y); await sleep(1500); }

// Золото: у нас 0 действий — сначала проверим, что плитка не открывается; используем новую игру.
out.goldTileDisabled = await tapNode('КУПИТЬ ЗОЛОТО');
await sleep(800);
return out;
