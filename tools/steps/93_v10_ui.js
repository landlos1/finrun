// v1.0 UI-проверка + скриншоты (390×844 @2x) + скриншоты для RuStore (432×768 @2.5 = 1080×1920)
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
const wheel = async (dy, x = 195, y = 450) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseWheel', x, y, deltaX: 0, deltaY: dy });
};
const VW = () => evalJs('window.innerWidth');
const VH = () => evalJs('window.innerHeight');
const nodes = () => evalJs(`(() => {
  return [...document.querySelectorAll('flt-semantics')].map(e => {
    const r = e.getBoundingClientRect();
    return {
      role: e.getAttribute('role') || '',
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 220),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 300),
      x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2),
      w: Math.round(r.width), h: Math.round(r.height),
    };
  }).filter(n => n.w > 0 && n.h > 0);
})()`);
const find = async (needle, opts = {}) => {
  const all = await nodes();
  const vw = await VW();
  const vh = await VH();
  const minY = opts.minY ?? 0, maxY = opts.maxY ?? vh;
  const cands = all.filter(n => {
    const t = (n.label + ' ' + n.text);
    const ok = opts.exact ? (n.text === needle || n.label === needle) : t.includes(needle);
    return ok && n.w > 4 && n.h > 4 && n.x > 0 && n.x < vw && n.y > minY && n.y < maxY;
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
const tapScrolled = async (needle, opts = {}) => {
  const vw = await VW(), vh = await VH();
  const minY = opts.minY ?? 30, maxY = opts.maxY ?? (vh - 2);
  for (let i = 0; i < 14; i++) {
    const n = await find(needle, { ...opts, minY, maxY });
    if (n) { await click(n.x, n.y); return { ok: true, tries: i, t: (n.text || n.label).slice(0, 60), x: n.x, y: n.y }; }
    await wheel(420, opts.wx ?? Math.round(vw / 2), opts.wy ?? Math.round(vh * 0.55));
    await sleep(550);
  }
  return { ok: false, needle };
};
const hasText = async (needle) => {
  const all = await nodes();
  return all.some(n => (n.text + ' ' + n.label).replace(/\s+/g, ' ').includes(needle));
};
const buttons = async () => {
  const vh = await VH();
  return (await nodes()).filter(n => (n.role === 'button' || n.role === 'tab') && n.y > 30 && n.y < vh - 10)
    .map(n => (n.text || n.label).slice(0, 70) + '@' + n.x + ',' + n.y);
};
// Закрыть карточку/диалог: кликаем по кнопке внутри модального окна (не по нижним вкладкам).
const closeModal = async (preferText) => {
  const vh = await VH();
  const all = await nodes();
  let cands = all.filter(n => n.role === 'button' && n.y > 80 && n.y < vh - 90 && n.w > 80 && (n.text || n.label).length > 2);
  if (!cands.length) return null;
  if (preferText) {
    const p = cands.filter(n => (n.text || n.label).includes(preferText));
    if (p.length) cands = p;
  }
  // «Пропустить» / «Отказаться» / «Закрыть» — предпочитаем нижнюю кнопку безопасного выбора
  cands.sort((a, b) => b.y - a.y);
  const c = cands[0];
  await click(c.x, c.y); await sleep(1000);
  return (c.text || c.label).slice(0, 60);
};
const boot = async (url) => {
  await send('Page.navigate', { url });
  await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
  await sleep(6500);
  await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
  await sleep(1300);
};
const out = {};
let vhA = 844;

// ================= A. Функциональная проверка v1.0 (390×844 @2x) =================
await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
await boot('http://127.0.0.1:8791/?v=' + Date.now());
out.homeVersion = (await nodes()).map(n => n.text).filter(t => /v\s?1\.0/.test(t)).slice(0, 2).map(t => t.slice(0, 90));
await shot('v10_01_home.png');
out.tapNext = await tap('ДАЛЕЕ'); await sleep(1700);
await shot('v10_02_character.png');
out.tapSkip = await tapScrolled('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА'); await sleep(1000);
await shot('v10_02b_character_skip.png');
await wheel(-6000); await sleep(700);
await tap('ЖЕНЩИНА', { maxY: vhA }); await sleep(500);
out.tapStart = await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(3800);
await shot('v10_03_board.png');
const boardNodes = (await nodes()).map(n => n.text || n.label);
out.boardTicker = boardNodes.filter(t => t.includes('ЦИКЛ') && t.includes('ВКЛАД')).slice(0, 1).map(t => t.slice(-120));
out.boardActionSub = boardNodes.filter(t => /В ЗАПАСЕ/.test(t)).slice(0, 1).map(t => t.slice(0, 80));
out.tapRoll = await tap('БРОСИТЬ КУБИК'); await sleep(1600);
out.cardAfterRoll = await buttons();
out.closedCard = await closeModal('Пропустить'); await sleep(700);
await shot('v10_04_after_card.png');
out.tapMarketTab = await tap('РЫНОК', { minY: 700, maxY: 844 }); await sleep(1300);
await shot('v10_05_market.png');
out.marketHasActions = (await nodes()).map(n => n.text || n.label).filter(t => /ДЕЙСТВИЯ \d\/\d/.test(t)).slice(0, 1);
out.tapCatalog = await tapScrolled('КУПИТЬ БИЗНЕС', { exact: false }); await sleep(1200);
await shot('v10_06_business_catalog.png');
out.catalogButtons = await buttons();
out.tapClose = await closeModal('ЗАКРЫТЬ'); await sleep(900);
out.tapDiaryTab = await tap('ДНЕВНИК', { minY: 700, maxY: 844 }); await sleep(1300);
await shot('v10_07_diary.png');
out.diaryHasFinish = await hasText('ЗАВЕРШИТЬ ПАРТИЮ');
out.tapFinish1 = await tapScrolled('ЗАВЕРШИТЬ ПАРТИЮ'); await sleep(700);
await shot('v10_08_diary_armed.png');
out.tapFinish2 = await tapScrolled('НАЖМИТЕ ЕЩЁ РАЗ'); await sleep(1800);
await shot('v10_09_result_quit.png');
out.quitResultText = (await nodes()).map(n => n.text || n.label).filter(t => /ВЫХОД|РЕШЕНИЮ|ЗАВЕРШЕНА|МЕСЯЦЕ/i.test(t)).slice(0, 6).map(t => t.slice(0, 90));
await boot('http://127.0.0.1:8791/?demo=result&v=' + Date.now());
await shot('v10_10_result_demo.png');

// ================= B. Скриншоты для RuStore (432×768 @2.5 = 1080×1920) =================
await send('Emulation.setDeviceMetricsOverride', { width: 432, height: 768, deviceScaleFactor: 2.5, mobile: true });
await boot('http://127.0.0.1:8791/?v=' + Date.now());
await sleep(900);
await shot('ru_01_home.png');
await tap('ДАЛЕЕ'); await sleep(1700);
await shot('ru_02_character.png');
out.ruSkip = await tapScrolled('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА'); await sleep(900);
out.ruStart = await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(3600);
await shot('ru_03_board.png');
out.ruRoll = await tap('БРОСИТЬ КУБИК'); await sleep(1600);
await shot('ru_04_card.png');
out.ruClosed = await closeModal('Пропустить'); await sleep(800);
await shot('ru_04b_after_card.png');
await tap('РЫНОК', { minY: 640, maxY: 768 }); await sleep(1300);
await shot('ru_05_market.png');
out.ruCatalogTap = await tapScrolled('КУПИТЬ БИЗНЕС', { exact: false }); await sleep(1200);
await shot('ru_06_business.png');
out.ruClose = await closeModal('ЗАКРЫТЬ'); await sleep(800);
await tap('ДНЕВНИК', { minY: 640, maxY: 768 }); await sleep(1300);
await shot('ru_07_diary.png');
await boot('http://127.0.0.1:8791/?demo=result&v=' + Date.now());
await shot('ru_08_result.png');
out.ruEnd = await hasText('ФИНАНСОВАЯ');
return out;
