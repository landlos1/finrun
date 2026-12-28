// QA v1.0 · проверка взаимодействий UI (390×844 @2x) + узкий экран 320×640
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
      disabled: e.getAttribute('aria-disabled') === 'true' || e.hasAttribute('aria-hidden') === false ? (e.getAttribute('aria-disabled') === 'true') : false,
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
const boot = async (url) => {
  await send('Page.navigate', { url });
  await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
  await sleep(6500);
  await evalJs("(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); })()");
  await sleep(1300);
};
const out = {};

// ================= 1. Лимит действий и состояние кнопок =================
await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
await boot('http://127.0.0.1:8791/?v=' + Date.now());
await tap('ДАЛЕЕ'); await sleep(1700);
await tapScrolled('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА'); await sleep(900);
await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(3600);
out.q1_start = (await texts()).filter(t => /ДЕЙСТВИЯ|В ЗАПАСЕ|МЕСЯЦ/.test(t)).slice(0, 3);
// тратим 3 действия на вкладке НАВЫКИ
await tap('НАВЫКИ', { minY: 700, maxY: 844 }); await sleep(1200);
for (let i = 0; i < 3; i++) {
  const t = await tapScrolled('+0.5', { minY: 100, maxY: 700 });
  if (!t.ok) { out.q1_studyFail = i; break; }
  await sleep(700);
}
out.q1_after3 = (await texts()).filter(t => /ДЕЙСТВИЯ|ЗАКОНЧИЛИСЬ|лимит/i.test(t)).slice(0, 4);
await shot('qa_01_actions_spent.png');
// 4-е действие: пробуем ещё раз учиться
const fourth = await tapScrolled('+0.5', { minY: 100, maxY: 700 });
await sleep(700);
out.q1_fourth = { tapped: fourth.ok, log: (await texts()).filter(t => /Лимит действий/i.test(t)).slice(0, 2) };
await shot('qa_02_fourth_action.png');

// ================= 2. Диалог покупки: не хватает денег, КУПИТЬ неактивна, есть «В КРЕДИТ» =================
await tap('РЫНОК', { minY: 700, maxY: 844 }); await sleep(1200);
out.q2_marketHead = (await texts()).filter(t => /ДЕЙСТВИЯ \d\/\d/.test(t)).slice(0, 2);
await tapScrolled('КУПИТЬ БИЗНЕС', { exact: false }); await sleep(1200);
const catBtns = await nodes();
out.q2_catalog = catBtns.filter(n => n.role === 'button').map(n => (n.text || n.label).slice(0, 40) + '@' + n.x + ',' + n.y).slice(0, 14);
await shot('qa_03_business_catalog.png');
await tapScrolled('ЗАКРЫТЬ'); await sleep(900);

// ================= 3. Двойной тап по подтверждению (защита от двойной покупки) =================
await tapScrolled('КУПИТЬ АКЦИИ', { exact: false }); await sleep(1200);
const confirmBtn = await find('КУПИТЬ', { minY: 200, maxY: 700 });
out.q3_confirmFound = !!confirmBtn;
if (confirmBtn) {
  const before = await texts();
  await click(confirmBtn.x, confirmBtn.y);
  await click(confirmBtn.x, confirmBtn.y); // двойной тап
  await sleep(1200);
  out.q3_logs = (await texts()).filter(t => /Купил акции|Сделка не проведена|Не хватило/i.test(t)).slice(0, 3);
  await shot('qa_04_double_tap.png');
}
await tapScrolled('ЗАКРЫТЬ'); await sleep(800);

// ================= 4. Событие: подсказки и «чему учит» =================
let ev = null;
for (let i = 0; i < 12 && !ev; i++) {
  await tap('БРОСИТЬ КУБИК'); await sleep(1400);
  const t = (await texts()).join(' | ');
  if (/ЧЕМУ УЧИТ|чему учит/i.test(t)) ev = { i, hasCoach: true };
  else if (/СДЕЛКА|СОБЫТИЕ|ТРАТА/i.test(t)) { await tapScrolled('Пропустить'); await sleep(700); }
  else { await tap('ДНЕВНИК', { minY: 700, maxY: 844 }); await sleep(600); await tap('ДОСКА', { minY: 700, maxY: 844 }); await sleep(600); }
}
out.q4_eventCoach = ev;
await shot('qa_05_event_card.png');
if (ev) { await tapScrolled('Пропустить'); await sleep(600); }

// ================= 5. 24-й месяц: баннер рубежа =================
for (let i = 0; i < 30; i++) {
  const banner = await find('ПОДВЕСТИ ИТОГИ', { minY: 0, maxY: 844 });
  if (banner) break;
  await tap('БРОСИТЬ КУБИК'); await sleep(1200);
  await tapScrolled('Пропустить'); await sleep(400);
}
out.q5_banner = (await texts()).filter(t => /МЕСЯЦА ПОЗАДИ|ПОДВЕСТИ ИТОГИ|ИГРАТЬ ДАЛЬШЕ/i.test(t)).slice(0, 4);
await shot('qa_06_milestone_banner.png');
out.q5_playMore = await tap('ИГРАТЬ ДАЛЬШЕ'); await sleep(1200);
out.q5_bannerGone = !(await hasText('ПОДВЕСТИ ИТОГИ'));
out.q5_monthAfter = (await texts()).filter(t => /МЕСЯЦ \d+/.test(t)).slice(0, 2);
// ещё один ход после рубежа — игра продолжается
await tap('БРОСИТЬ КУБИК'); await sleep(1400);
out.q5_afterRoll = (await texts()).filter(t => /МЕСЯЦ \d+/.test(t)).slice(0, 2);
await tapScrolled('Пропустить'); await sleep(500);

// ================= 6. Досрочный финал из «Дневника» =================
await tap('ДНЕВНИК', { minY: 700, maxY: 844 }); await sleep(1200);
out.q6_finishBtn = await hasText('ЗАВЕРШИТЬ ПАРТИЮ');
await tapScrolled('ЗАВЕРШИТЬ ПАРТИЮ'); await sleep(600);
out.q6_armed = await hasText('НАЖМИТЕ ЕЩЁ РАЗ');
await shot('qa_07_finish_armed.png');
await tapScrolled('НАЖМИТЕ ЕЩЁ РАЗ'); await sleep(1800);
out.q6_result = (await texts()).filter(t => /ВЫХОД ПО РЕШЕНИЮ|ПАРТИЯ ЗАВЕРШЕНА|ИЗ 100/i.test(t)).slice(0, 4);
await shot('qa_08_result.png');
await tap('СЫГРАТЬ ЕЩЁ'); await sleep(2500);
out.q6_again = (await texts()).filter(t => /ВЫБОР ПЕРСОНАЖА|ВЫБЕРИ СТРАНУ|НАЧАТЬ ИГРУ/i.test(t)).slice(0, 3);
await shot('qa_09_after_again.png');

// ================= 7. КНДР: цель и недоступные действия =================
await boot('http://127.0.0.1:8791/?v=' + Date.now());
await tap('ЭКСТРИМ'); await sleep(1200);
await tapScrolled('КОРЕЯ', { exact: false }); await sleep(900);
out.q7_prkSelected = (await texts()).filter(t => /КОРЕЯ/i.test(t)).slice(0, 3);
await shot('qa_10_prk_country.png');
await tap('ДАЛЕЕ'); await sleep(1700);
await tapScrolled('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА'); await sleep(800);
await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(3600);
const prkTexts = await texts();
out.q7_board = prkTexts.filter(t => /МЕСЯЦ|ПОТОК|ВКЛАД|КРЕДИТ|ЦИКЛ/i.test(t)).slice(0, 4);
await tap('РЫНОК', { minY: 700, maxY: 844 }); await sleep(1200);
out.q7_market = (await texts()).filter(t => /АКЦИИ|БИЗНЕС|ВКЛАД|ЗОЛОТО/i.test(t)).slice(0, 8);
await shot('qa_11_prk_market.png');

// ================= 8. Расширенные финансы: отчёт, конверты, страховка, отдых =================
await boot('http://127.0.0.1:8791/?v=' + Date.now());
await tap('ДАЛЕЕ'); await sleep(1700);
await tapScrolled('РАСШИРЕННЫЕ ФИНАНСЫ'); await sleep(800);
out.q8_expandedOn = (await texts()).filter(t => /РАСШИРЕННЫЕ ФИНАНСЫ/i.test(t)).slice(0, 2);
await tapScrolled('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА'); await sleep(700);
await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(3600);
out.q8_tabs = (await nodes()).filter(n => n.role === 'tab').map(n => (n.text || n.label).slice(0, 20));
await tap('ОТЧЁТ', { minY: 700, maxY: 844 }); await sleep(1400);
await shot('qa_12_report_top.png');
out.q8_report = (await texts()).filter(t => /КОНВЕРТ|ПОДУШКА|ПОЛИС|СТРАХ|ПОДПИСК|МОСТ|ОТЧЁТ/i.test(t)).slice(0, 8);
await wheel(500); await sleep(800);
await shot('qa_13_report_scrolled.png');

// ================= 9. Узкий экран 320×640: переполнения и обрезки =================
await send('Emulation.setDeviceMetricsOverride', { width: 320, height: 640, deviceScaleFactor: 2.5, mobile: true });
await boot('http://127.0.0.1:8791/?v=' + Date.now());
await shot('qa_14_narrow_home.png');
await tap('ДАЛЕЕ'); await sleep(1700);
await shot('qa_15_narrow_character.png');
await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(3600);
await shot('qa_16_narrow_board.png');
const narrow = await texts();
out.q9_narrowOverflow = narrow.filter(t => /overflow|RenderFlex/i.test(t)).slice(0, 3);
out.q9_narrowHeads = narrow.filter(t => /ФИНБЕГ|МЕСЯЦ|НАЛИЧНЫЕ|СВОБОДА/i.test(t)).slice(0, 5);
return out;
