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
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 120),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 180),
      x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2),
      w: Math.round(r.width), h: Math.round(r.height),
    };
  }).filter(n => n.w > 0 && n.h > 0);
})()`);
const find = async (needle, opts = {}) => {
  const all = await nodes();
  const minY = opts.minY ?? 0, maxY = opts.maxY ?? 844;
  const cands = all.filter(n => {
    const t = (n.label + ' ' + n.text);
    const ok = opts.exact ? (n.text === needle || n.label === needle) : t.includes(needle);
    return ok && n.w > 4 && n.h > 4 && n.x > 0 && n.x < 390 && n.y > minY && n.y < maxY;
  });
  cands.sort((a, b) => {
    const pa = (a.role === 'button' || a.role === 'tab') ? 0 : 1;
    const pb = (b.role === 'button' || b.role === 'tab') ? 0 : 1;
    if (pa !== pb) return pa - pb;
    return a.w * a.h - b.w * b.h;
  });
  return cands[0] || null;
};
const tap = async (needle, opts = {}) => {
  const n = await find(needle, opts);
  if (!n) return { ok: false, needle };
  await click(n.x, n.y);
  return { ok: true, t: (n.text || n.label).slice(0, 60), x: n.x, y: n.y };
};
// Ищем элемент в прокручиваемом списке: если не виден — крутим колесо вниз.
const tapScrolled = async (needle, opts = {}) => {
  const minY = opts.minY ?? 70, maxY = opts.maxY ?? 790;
  for (let i = 0; i < 14; i++) {
    const n = await find(needle, { ...opts, minY, maxY });
    if (n) { await click(n.x, n.y); return { ok: true, tries: i, t: (n.text || n.label).slice(0, 60), x: n.x, y: n.y }; }
    await wheel(420, opts.wx ?? 195, opts.wy ?? 430);
    await sleep(550);
  }
  return { ok: false, needle };
};
const brief = async (minY = 0, maxY = 844) => (await nodes()).filter(n => n.role === 'button' && n.y > minY && n.y < maxY).map(n => `${(n.text || n.label).slice(0, 60)}@${n.x},${n.y}`);

const out = {};
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(6000);
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1200);
await tap('ДАЛЕЕ'); await sleep(1700);
await tap('РАСШИРЕННЫЕ ФИНАНСЫ'); await sleep(800);
await tap('НАЧАТЬ ИГРУ'); await sleep(3600);
await tap('РЫНОК', { minY: 790 }); await sleep(1500);
await shot('v08_01_market_top.png');

// Автомобиль: диалог, выбор класса, встроенный кредит.
out.carTile = await tapScrolled('КУПИТЬ АВТОМОБИЛЬ', { minY: 70, maxY: 800 });
await sleep(1300);
await shot('v08_02_car_dialog.png');
out.carDialogButtons = (await nodes()).filter(n => n.role === 'button' && n.y > 40 && n.y < 820).map(n => (n.text || n.label).slice(0, 40) + '@' + n.y);
out.pickUniversal = await tap('УНИВЕРСАЛ'); await sleep(900);
await shot('v08_03_car_universal.png');
// Прокручиваем диалог вниз, чтобы найти кнопку кредита.
out.carCreditToggle = null;
for (let i = 0; i < 8 && !out.carCreditToggle?.ok; i++) {
  out.carCreditToggle = await tap('ВЗЯТЬ КРЕДИТ И ПРОДОЛЖИТЬ', { minY: 70, maxY: 790 });
  if (!out.carCreditToggle.ok) { await wheel(420, 195, 450); await sleep(500); }
}
await sleep(1100);
await shot('v08_04_car_credit.png');
out.carCreditNodes = (await nodes()).filter(n => n.y > 60 && n.y < 800 && ((n.text || n.label).length > 0)).map(n => `${n.role}:${(n.text || n.label).slice(0, 80)}`).slice(0, 22);
// Закрываем панель кредита (ОТМЕНА) и диалог (ЗАКРЫТЬ).
out.cancel = await tap('ОТМЕНА'); await sleep(800);
out.closeCar = await tap('ЗАКРЫТЬ'); await sleep(900);

// Каталог бизнесов: «В КРЕДИТ» → встроенный блок → покупка в кредит.
await tapScrolled('КУПИТЬ БИЗНЕС', { minY: 70, maxY: 800 });
await sleep(1300);
await shot('v08_05_catalog_initial.png');
out.catalogButtons = (await nodes()).filter(n => n.role === 'button' && n.y > 40 && n.y < 810).map(n => (n.text || n.label).slice(0, 30) + '@' + n.y);
out.tapCredit = await tap('В КРЕДИТ'); await sleep(1300);
await shot('v08_06_catalog_credit.png');
out.creditPanelTexts = (await nodes()).filter(n => (n.text || n.label).includes('КРЕДИТ БАНКА') || (n.text || n.label).includes('₣1 550') || (n.text || n.label).includes('нужно')).map(n => (n.text || n.label).slice(0, 130)).slice(0, 8);
// Подтверждаем: ищем кнопку «ВЗЯТЬ КРЕДИТ И КУПИТЬ» (прокручивая окно каталога).
out.buyCredit = null;
for (let i = 0; i < 10 && !out.buyCredit?.ok; i++) {
  out.buyCredit = await tap('ВЗЯТЬ КРЕДИТ И КУПИТЬ', { minY: 70, maxY: 790 });
  if (!out.buyCredit.ok) { await wheel(430, 195, 450); await sleep(500); }
}
await sleep(1800);
await shot('v08_07_market_after_credit_buy.png');
out.afterBuy = (await nodes()).filter(n => n.role === 'button' && n.y > 60 && n.y < 800).map(n => (n.text || n.label).slice(0, 55)).slice(0, 14);
return out;
