await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
await send('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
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
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 120),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 150),
      x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2),
      w: Math.round(r.width), h: Math.round(r.height),
    };
  }).filter(n => n.w > 0 && n.h > 0);
})()`);
const tapNode = async (needle, opts = {}) => {
  const all = await nodes();
  const minY = opts.minY ?? -100, maxY = opts.maxY ?? 1000;
  const cands = all.filter(n => (n.label + ' ' + n.text).includes(needle) && n.w > 4 && n.h > 4 && n.x > -30 && n.x < 420 && n.y > minY && n.y < maxY);
  cands.sort((a, b) => {
    const pa = (a.role === 'button' || a.role === 'tab') ? 0 : 1;
    const pb = (b.role === 'button' || b.role === 'tab') ? 0 : 1;
    if (pa !== pb) return pa - pb;
    return a.w * a.h - b.w * b.h;
  });
  if (!cands.length) return { ok: false, needle };
  const n = cands[0];
  await click(n.x, n.y);
  return { ok: true, role: n.role, t: (n.text || n.label).slice(0, 70), x: n.x, y: n.y };
};
const has = async (needle) => (await nodes()).some(n => (n.label + ' ' + n.text).includes(needle));

await send('Page.navigate', { url: 'https://landlos1.github.io/finrun/?v=' + Date.now() });
const r = await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(8500);
await shot('pub_v06_01_home.png');
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1400);
const out = {};
out.title = await evalJs('document.title');
out.href = await evalJs('location.href');
out.version = await evalJs("document.querySelector('script[src*=\"flutter_bootstrap\"]') ? 'bootstrap-ok' : 'no'");
out.next = await tapNode('ДАЛЕЕ'); await sleep(2000);
await shot('pub_v06_02_char.png');
out.exp = await tapNode('РАСШИРЕННЫЕ ФИНАНСЫ'); await sleep(900);
out.start = await tapNode('НАЧАТЬ ИГРУ'); await sleep(3800);
await tapNode('РЫНОК', { minY: 790 }); await sleep(1600);
await shot('pub_v06_03_market.png');
out.marketHas7 = await has('7 ВИДОВ');
out.openCatalog = await tapNode('КУПИТЬ БИЗНЕС'); await sleep(1300);
await shot('pub_v06_04_catalog.png');
out.catalogHasVending = await has('ВЕНДИНГ');
out.catalogHasDigital = await has('ЦИФРОВОЙ ПРОДУКТ');
out.catalogHasProfitNote = await has('после операционных расходов');
out.closeCatalog = await tapNode('ЗАКРЫТЬ'); await sleep(900);
out.openLoan = await tapNode('КРЕДИТ В БАНКЕ'); await sleep(1300);
await shot('pub_v06_05_loan.png');
out.loanHasTitle = await has('КРЕДИТ БАНКА');
out.loanHasAnnuity = await has('Всего выплат');
out.loanHasOverpay = await has('Переплата');
out.term24 = await tapNode('24 мес.'); await sleep(700);
await shot('pub_v06_06_loan24.png');
out.closeLoan = await tapNode('ЗАКРЫТЬ'); await sleep(900);
return out;
