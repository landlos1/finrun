// Нейрособытия v1.0: тумблер на экране персонажа + карточка «СОБЫТИЕ · ИИ» на доске.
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
const allTexts = async () => (await nodes()).map(n => n.text || n.label);
const hasText = async (needle) => (await allTexts()).some(t => (t || '').includes(needle));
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
  for (let i = 0; i < 16; i++) {
    const n = await find(needle, { ...opts, minY, maxY });
    if (n) { await click(n.x, n.y); return { ok: true, tries: i, t: (n.text || n.label).slice(0, 60), x: n.x, y: n.y }; }
    await wheel(420, opts.wx ?? Math.round(vw / 2), opts.wy ?? Math.round(vh * 0.55));
    await sleep(500);
  }
  return { ok: false, needle };
};
// Закрыть карточку события/диалог безопасной нижней кнопкой.
const closeModal = async (preferText) => {
  const vh = await VH();
  const all = await nodes();
  let cands = all.filter(n => n.role === 'button' && n.y > 80 && n.y < vh - 90 && n.w > 80 && (n.text || n.label).length > 2);
  if (!cands.length) return null;
  if (preferText) {
    const p = cands.filter(n => (n.text || n.label).includes(preferText));
    if (p.length) cands = p;
  }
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

// 390×844 @2 — телефон.
await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
await boot('http://127.0.0.1:8791/?v=' + Date.now());

await tap('ДАЛЕЕ'); await sleep(1700);

// Экран персонажа: тумблер нейрособытий (сначала — найти, не нажимая).
const t0 = await find('НЕЙРОСОБЫТИЯ · ЭКСПЕРИМЕНТ');
out.toggleFound = !!t0;
await sleep(500);
await shot('ai_01_toggle_off.png');
// Включаем тумблер.
out.toggleOn = await tapScrolled('НЕЙРОСОБЫТИЯ · ЭКСПЕРИМЕНТ');
await sleep(900);
out.keyField = await hasText('API-ключ DeepSeek');
await shot('ai_02_toggle_on.png');

// Женщина + старт партии.
await wheel(-6000); await sleep(700);
await tap('ЖЕНЩИНА', { maxY: 844 }); await sleep(400);
out.start = await tapScrolled('НАЧАТЬ ИГРУ'); await sleep(4200);
await shot('ai_03_board.png');

// Бросаем до первой карточки с бейджем «СОБЫТИЕ · ИИ» (пул и шанс 0.5).
out.badge = null;
for (let i = 0; i < 14 && !out.badge; i++) {
  const roll = await tap('БРОСИТЬ КУБИК');
  if (!roll.ok) { out.badge = 'no roll button at try ' + i; break; }
  await sleep(5500); // ход + префетч ИИ (до 15 с, обычно быстрее)
  const texts = await allTexts();
  if (texts.some(t => t.includes('СОБЫТИЕ · ИИ'))) {
    out.badge = 'found on roll ' + (i + 1);
    await shot('ai_04_ai_card.png');
    out.badgeText = texts.filter(t => /СОБЫТИЕ|ИИ|обучает/i.test(t)).slice(0, 6).map(t => t.slice(0, 140));
    break;
  }
  // Закрыть обычную карточку, если открылась.
  const closed = await closeModal('Пропустить');
  if (closed) out['closed' + i] = closed;
  await sleep(600);
}
if (!out.badge) { out.badge = 'not found'; await shot('ai_04_no_badge.png'); }

// Дневник: смотрим, попала ли ИИ-карточка в лог.
await tap('ДНЕВНИК', { minY: 700, maxY: 844 }); await sleep(1500);
out.diaryAi = (await allTexts()).filter(t => /ИИ|нейро/i.test(t)).slice(0, 4).map(t => t.slice(0, 140));
await shot('ai_05_diary.png');

return out;
