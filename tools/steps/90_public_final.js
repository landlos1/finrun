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
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 200),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 400),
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
  return { ok: true, t: (n.text || n.label).slice(0, 60), x: n.x, y: n.y };
};
const has = async (needle) => (await nodes()).some(n => (n.label + ' ' + n.text).includes(needle));

await send('Page.navigate', { url: 'https://landlos1.github.io/finrun/?v=' + Date.now() });
await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(8500);
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1400);
const out = {};
await tapNode('ДАЛЕЕ'); await sleep(1900);
await tapNode('РАСШИРЕННЫЕ ФИНАНСЫ'); await sleep(800);
await tapNode('НАЧАТЬ ИГРУ'); await sleep(3600);
await tapNode('РЫНОК', { minY: 790 }); await sleep(1500);
// Покупаем вендинг после кредита: берём кредит, затем каталог.
await tapNode('КРЕДИТ В БАНКЕ'); await sleep(1200);
out.loanOpened = await has('КРЕДИТ БАНКА');
const minus = (await nodes()).filter(n => n.text === '−' && n.w === 44);
out.minusCount = minus.length;
for (let i = 0; i < 12 && minus.length; i++) { await click(minus[0].x, minus[0].y); await sleep(350); }
out.zeroReason = await has('Сумма кредита должна быть больше нуля');
const take = (await nodes()).find(n => (n.text || '').startsWith('ВЗЯТЬ'));
out.takeAtZero = take ? take.text.slice(0, 40) : null;
// Возвращаем «+» три раза и берём.
const plus = (await nodes()).find(n => n.text === '+' && n.w === 44);
for (let i = 0; i < 3 && plus; i++) { await click(plus.x, plus.y); await sleep(400); }
const take2 = (await nodes()).find(n => (n.text || '').startsWith('ВЗЯТЬ') && n.w > 100);
if (take2) { await click(take2.x, take2.y); await sleep(1500); }
await shot('pub_v06_07_after_loan.png');
out.loanTaken = await has('ПОГАСИТЬ ДОЛГ');
await tapNode('КУПИТЬ БИЗНЕС'); await sleep(1300);
out.catalogNewText = await has('кнопка «КУПИТЬ» активна');
await shot('pub_v06_08_catalog_final.png');
return out;
