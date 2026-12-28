// QA v1.0 · часть 2: рубеж 24 месяцев, лимит действий, КНДР, expanded, узкий экран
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
      label: (e.getAttribute('aria-label') || '').replace(/\\s+/g, ' ').trim().slice(0, 240),
      text: (e.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 320),
      x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2),
      w: Math.round(r.width), h: Math.round(r.height),
    };
  }).filter(n => n.w > 0 && n.h > 0);
})()`);
const texts = async () => (await nodes()).map(n => n.text || n.label);
const find = async (needle, opts = {}) => {
  const all = await nodes();
  const vw = await VW(), vh = await VH();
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
  return { ok: true, t: (n.text || n.label).slice(0, 70), x: n.x, y: n.y };
};
const tapScrolled = async (needle, opts = {}) => {
  const vw = await VW(), vh = await VH();
  const minY = opts.minY ?? 30, maxY = opts.maxY ?? (vh - 2);
  for (let i = 0; i < 14; i++) {
    const n = await find(needle, { ...opts, minY, maxY });
    if (n) { await click(n.x, n.y); return { ok: true, tries: i, t: (n.text || n.label).slice(0, 70), x: n.x, y: n.y }; }
    await wheel(420, opts.wx ?? Math.round(vw / 2), opts.wy ?? Math.round(vh * 0.55));
    await sleep(550);
  }
  return { ok: false, needle };
};
const hasText = async (needle) => (await texts()).some(t => t.replace(/\s+/g, ' ').includes(needle));
// Закрыть открытую карточку клетки: жмём отказ/пропуск внутри модалки (не нижние вкладки).
const dismissCard = async () => {
  const vh = await VH();
  const all = await nodes();
  const cands = all.filter(n => n.role === 'button' && n.y > 70 && n.y < vh - 95 && n.w > 90 && (n.text || n.label).length > 2);
  if (!cands.length) return null;
  const safe = ['Пропустить', 'Отказаться', 'Удержаться', 'Оставить', 'Переждать', 'Не покупать', 'Пройти мимо', 'ЗАКРЫТЬ', 'Отойти'];
  let pick = null;
  for (const s of safe) {
    const m = cands.filter(n => (n.text || n.label).includes(s));
    if (m.length) { pick = m[m.length - 1]; break; }
  }
  if (!pick) pick = cands.sort((a, b) => b.y - a.y)[0];
  await click(pick.x, pick.y);
  await sleep(900);
  return (pick.text || pick.label).slice(0, 60);
};
const boot = async (url) => {
  await send('Page.navigate', { url });
  await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
  await sleep(6500);
  await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
  await sleep(1300);
};
const startGame = async () => {
  await tap('ДАЛЕЕ'); await sleep(1700);
  await tapScrolled('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА'); await sleep(800);
  await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(3600);
};
const out = {};

// ===== 1. Лимит действий: что происходит на 4-м действии =====
await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
await boot('http://127.0.0.1:8791/?v=' + Date.now());
await startGame();
await tap('НАВЫКИ', { minY: 700, maxY: 844 }); await sleep(1200);
for (let i = 0; i < 3; i++) { await tapScrolled('+0.5', { minY: 100, maxY: 700 }); await sleep(650); }
out.a_actionsAfter3 = (await texts()).filter(t => /ДЕЙСТВИЯ \d\/\d|закончилось/i.test(t)).slice(0, 3);
await tap('РЫНОК', { minY: 700, maxY: 844 }); await sleep(1200);
await shot('qa2_01_market_no_actions.png');
const dep = await tapScrolled('ВКЛАД 25%', { exact: false });
await sleep(900);
out.a_blockedLog = (await texts()).filter(t => /Лимит действий|закончились/i.test(t)).slice(0, 2);
out.a_tappedDeposit = dep.ok;
await shot('qa2_02_blocked_action.png');

// ===== 2. Доходим до 24-го месяца: баннер рубежа =====
let reached = false, rolls = 0, lastCard = null;
for (let i = 0; i < 46 && !reached; i++) {
  if (await find('ПОДВЕСТИ ИТОГИ')) { reached = true; break; }
  const r = await tap('БРОСИТЬ КУБИК');
  rolls++;
  await sleep(1300);
  if (await hasText('СДЕЛКА') || await hasText('СОБЫТИЕ') || await hasText('Импульсивная') || await hasText('РЫНОК') || await hasText('Передышка')) {
    lastCard = await dismissCard();
  }
  if (!r.ok) { await dismissCard(); }
}
out.b_rolls = rolls;
out.b_reachedBanner = reached;
out.b_monthNow = (await texts()).filter(t => /МЕСЯЦ \d+/.test(t)).slice(0, 2);
await shot('qa2_03_milestone_banner.png');
out.b_bannerText = (await texts()).filter(t => /МЕСЯЦА ПОЗАДИ|ПОДВЕСТИ ИТОГИ|ИГРАТЬ ДАЛЬШЕ/i.test(t)).slice(0, 4);
out.b_playMore = await tap('ИГРАТЬ ДАЛЬШЕ'); await sleep(1400);
out.b_bannerGone = !(await hasText('ПОДВЕСТИ ИТОГИ'));
out.b_afterPlay = (await texts()).filter(t => /МЕСЯЦ \d+/.test(t)).slice(0, 2);
await shot('qa2_04_after_play_more.png');
// ещё ход после рубежа
await tap('БРОСИТЬ КУБИК'); await sleep(1400);
await dismissCard();
out.b_monthAfterRoll = (await texts()).filter(t => /МЕСЯЦ \d+/.test(t)).slice(0, 2);
// финал из дневника
await tap('ДНЕВНИК', { minY: 700, maxY: 844 }); await sleep(1200);
await tapScrolled('ЗАВЕРШИТЬ ПАРТИЮ'); await sleep(700);
await tapScrolled('НАЖМИТЕ ЕЩЁ РАЗ'); await sleep(1900);
out.b_result = (await texts()).filter(t => /ВЫХОД ПО РЕШЕНИЮ|ПАРТИЯ ЗАВЕРШЕНА ВАМИ/i.test(t)).slice(0, 3);
await shot('qa2_05_result_after_24.png');

// ===== 3. КНДР: рынок и недоступные инструменты =====
await boot('http://127.0.0.1:8791/?v=' + Date.now());
await tap('ЭКСТРИМ'); await sleep(1200);
await tapScrolled('КОРЕЯ'); await sleep(900);
out.c_countryChosen = (await texts()).filter(t => /КОРЕЯ/i.test(t)).slice(0, 2);
await tap('ДАЛЕЕ'); await sleep(1700);
await tapScrolled('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА'); await sleep(800);
await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(3600);
await tap('РЫНОК', { minY: 700, maxY: 844 }); await sleep(1400);
const prk = await texts();
out.c_marketTitles = prk.filter(t => /^(В|К|А|Б|Т|У)\s/.test(t) || /ВКЛАД|АКЦИИ|ЗОЛОТО|ЖИЛЬЁ|БИЗНЕС|АВТОМОБИЛЬ|ТАКСИ|КУРЬЕР|КРЕДИТ|БЛАГОТВОР/i.test(t)).slice(0, 12);
out.c_hasStocks = prk.some(t => /КУПИТЬ АКЦИИ/i.test(t));
out.c_hasBusiness = prk.some(t => /КУПИТЬ БИЗНЕС/i.test(t));
await shot('qa2_06_prk_market.png');

// ===== 4. Расширенные финансы: вкладка ОТЧЁТ и полисы =====
await boot('http://127.0.0.1:8791/?v=' + Date.now());
await tap('ДАЛЕЕ'); await sleep(1700);
await tapScrolled('РАСШИРЕННЫЕ ФИНАНСЫ'); await sleep(900);
out.d_expandedFlag = (await texts()).filter(t => /РАСШИРЕННЫЕ ФИНАНСЫ/i.test(t)).slice(0, 1).map(t => t.slice(0, 120));
await tapScrolled('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА'); await sleep(700);
await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(3600);
const tabs = (await nodes()).filter(n => n.role === 'tab' || /ДОСКА|РЫНОК|НАВЫКИ|ДНЕВНИК|ОТЧЁТ/.test(n.text)).map(n => (n.text || n.label).slice(0, 20));
out.d_tabs = [...new Set(tabs)].slice(0, 8);
await tap('ОТЧЁТ', { minY: 700, maxY: 844 }); await sleep(1400);
await shot('qa2_07_report.png');
out.d_reportBlocks = (await texts()).filter(t => /КОНВЕРТЫ|ПОЛИСЫ|АВТОПРАВИЛА|ПОДПИСКИ|МОСТ|БЮДЖЕТ/i.test(t)).slice(0, 6);
// отдых и страховка
const rest = await tapScrolled('ОТДЫХ', { exact: false, maxY: 700 });
out.d_restTap = rest;

// ===== 5. Узкий экран 320×640 =====
await send('Emulation.setDeviceMetricsOverride', { width: 320, height: 640, deviceScaleFactor: 2.5, mobile: true });
await boot('http://127.0.0.1:8791/?v=' + Date.now());
await shot('qa2_08_narrow_home.png');
await tap('ДАЛЕЕ'); await sleep(1700);
await shot('qa2_09_narrow_character.png');
await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(3600);
await shot('qa2_10_narrow_board.png');
const ntexts = await texts();
out.e_narrowHeads = ntexts.filter(t => /ФИНБЕГ|МЕСЯЦ|НАЛИЧНЫЕ|СВОБОДА|ДЕЙСТВИЯ/.test(t)).slice(0, 4);
// landscape
await send('Emulation.setDeviceMetricsOverride', { width: 740, height: 360, deviceScaleFactor: 2, mobile: true });
await sleep(1500);
await shot('qa2_11_landscape_board.png');
out.e_landscapeOk = (await texts()).some(t => /МЕСЯЦ/.test(t));
return out;
