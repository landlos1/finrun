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
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 160),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 260),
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
const tapScrolled = async (needle, opts = {}) => {
  const minY = opts.minY ?? 70, maxY = opts.maxY ?? 790;
  for (let i = 0; i < 16; i++) {
    const n = await find(needle, { ...opts, minY, maxY });
    if (n) { await click(n.x, n.y); return { ok: true, tries: i, t: (n.text || n.label).slice(0, 60), x: n.x, y: n.y }; }
    await wheel(420, opts.wx ?? 195, opts.wy ?? 430);
    await sleep(550);
  }
  return { ok: false, needle };
};
const visibleButtons = async () => (await nodes()).filter(n => (n.role === 'button' || n.role === 'tab') && n.y > 40 && n.y < 820).map(n => (n.text || n.label).slice(0, 60) + '@' + n.x + ',' + n.y);
const cardInfo = async () => {
  const all = await nodes();
  const txt = all.filter(n => n.y > 70 && n.y < 760 && (n.text || n.label).length > 25 && n.role !== 'button')
    .map(n => (n.text || n.label).slice(0, 120));
  const btns = all.filter(n => n.role === 'button' && n.y > 60 && n.y < 820).map(n => (n.text || n.label).slice(0, 90));
  return { txt: txt.slice(0, 6), btns: btns.slice(0, 10) };
};

const out = {};
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(6000);
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1200);
await tap('ДАЛЕЕ'); await sleep(1700);
out.toggleVisible = !!(await find('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА'));
await shot('v09_01_character_top.png');
// Прокручиваем экран персонажа до тумблера «ПРОПУСКАТЬ АНИМАЦИЮ ХОДА».
out.scrollSkip = await tapScrolled('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА', { minY: 70, maxY: 760 });
await sleep(1000);
await shot('v09_02_character_skip_on.png');
out.afterToggleTexts = (await nodes()).filter(n => (n.label + n.text).includes('АНИМАЦИЮ') || (n.label + n.text).includes('ВКЛ') || (n.label + n.text).includes('ВЫКЛ')).map(n => (n.text || n.label).slice(0, 90)).slice(0, 8);
await tap('НАЧАТЬ ИГРУ'); await sleep(3800);
await shot('v09_03_board_28_skip_on.png');
out.boardButtons = await visibleButtons();
out.boardHasSkips = (await nodes()).filter(n => (n.label + n.text).includes('ПРОПУСТИТЬ')).length;
// Быстрый ход: сразу бросок и результат.
await tap('БРОСИТЬ КУБИК'); await sleep(900);
await shot('v09_04_fast_roll.png');
out.fastCard = await cardInfo();
out.fastButtons = await visibleButtons();
// Если открылась карточка — закрываем выбором (последняя кнопка = безопасный вариант).
if (out.fastCard.btns.length > 0) {
  const all = await nodes();
  const cands = all.filter(n => n.role === 'button' && n.y > 80 && n.y < 800 && n.w > 80).sort((a, b) => b.y - a.y);
  if (cands.length) { await click(cands[0].x, cands[0].y); await sleep(900); }
}
await shot('v09_05_after_card.png');

// Второй заход: анимация включена (skip по умолчанию выключен), проверяем кнопку «ПРОПУСТИТЬ».
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(6000);
await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
await sleep(1200);
await tap('ДАЛЕЕ'); await sleep(1600);
await tap('НАЧАТЬ ИГРУ'); await sleep(3600);
await shot('v09_06_board_animation_on.png');
await tap('БРОСИТЬ КУБИК'); await sleep(220);
await shot('v09_07_rolling.png');
out.rollingButtons = await visibleButtons();
out.rollingHasSkip = (await nodes()).filter(n => (n.label + n.text).includes('ПРОПУСТИТЬ')).map(n => (n.text || n.label).slice(0, 50));
out.rollingBusy = (await nodes()).filter(n => (n.label + n.text).includes('БРОСАЕМ') || (n.label + n.text).includes('ФИШКА')).map(n => (n.text || n.label).slice(0, 50)).slice(0, 4);
// Ждём фазу движения и жмём «ПРОПУСТИТЬ».
await sleep(350);
await shot('v09_08_moving.png');
out.movingBusy = (await nodes()).filter(n => (n.label + n.text).includes('ФИШКА') || (n.label + n.text).includes('ПРОПУСТИТЬ')).map(n => (n.text || n.label).slice(0, 60)).slice(0, 6);
out.tapSkip = await tap('ПРОПУСТИТЬ');
await sleep(900);
await shot('v09_09_after_skip.png');
out.afterSkip = await cardInfo();
return out;
