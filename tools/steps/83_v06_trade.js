await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
const wheel = async (dy, x = 195, y = 450) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseWheel', x, y, deltaX: 0, deltaY: dy });
};
const nodes = () => evalJs(`(() => {
  return [...document.querySelectorAll('flt-semantics')].map(e => {
    const r = e.getBoundingClientRect();
    return {
      role: e.getAttribute('role') || '',
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 90),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 110),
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
  return { ok: true, role: n.role, t: (n.text || n.label).slice(0, 60), x: n.x, y: n.y };
};
const brief = async (roles = ['button', 'slider', 'tab']) => (await nodes())
  .filter(n => roles.includes(n.role) && n.y > 0 && n.y < 844)
  .map(n => `${n.role}:${(n.text || n.label).slice(0, 55)}@${n.x},${n.y}`);
const out = {};

await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(6000);
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1200);
await tapNode('ДАЛЕЕ'); await sleep(1600);
await tapNode('РАСШИРЕННЫЕ ФИНАНСЫ'); await sleep(800);
await tapNode('НАЧАТЬ ИГРУ'); await sleep(3000);
await tapNode('РЫНОК'); await sleep(1500);

// 1. Каталог бизнесов до кредита.
out.openCatalog = await tapNode('КУПИТЬ БИЗНЕС');
await sleep(1200);
await shot('v06_05_catalog.png');
out.catalog1 = await brief();
await wheel(700, 195, 500); await sleep(600);
await shot('v06_06_catalog_scrolled.png');
out.catalog2 = await brief();
await tapNode('ЗАКРЫТЬ'); await sleep(800);

// 2. Диалог кредита.
out.openLoan = await tapNode('КРЕДИТ В БАНКЕ');
await sleep(1200);
await shot('v06_07_loan.png');
out.loan1 = await brief();
out.plus = await tapNode('+', { exact: true }); await sleep(500);
await tapNode('+', { exact: true }); await sleep(500);
out.term24 = await tapNode('24 мес.'); await sleep(600);
await shot('v06_08_loan_24.png');
out.loan2 = await brief();

// 3. Берём кредит и смотрим «Рынок».
const take = (await nodes()).find(n => (n.text || n.label).startsWith('ВЗЯТЬ'));
out.takeBtn = take ? `${take.text.slice(0, 40)}@${take.x},${take.y}` : null;
if (take) { await click(take.x, take.y); await sleep(1500); }
await shot('v06_09_market_after_loan.png');
out.marketAfterLoan = await brief();

// 4. Каталог после кредита: покупаем вендинг.
await tapNode('КУПИТЬ БИЗНЕС'); await sleep(1200);
await shot('v06_10_catalog_after_loan.png');
out.catalogAfter = await brief();
const buy = (await nodes()).find(n => n.text === 'КУПИТЬ');
out.buyBtn = buy ? `${buy.text}@${buy.x},${buy.y}` : null;
if (buy) { await click(buy.x, buy.y); await sleep(900); }
await shot('v06_11_catalog_bought.png');
out.catalogBought = await brief();
await tapNode('ЗАКРЫТЬ'); await sleep(900);
await shot('v06_12_market_portfolio.png');
out.marketPortfolio = await brief();
return out;
