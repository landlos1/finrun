await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
const wheel = async (dy) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseWheel', x: 195, y: 420, deltaX: 0, deltaY: dy });
};
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await sleep(9000);
await click(149, 128); await sleep(700); // уровень 2 (чтобы потом вернуться на 3)
await click(241, 128); await sleep(700); // уровень 3
await click(195, 318); await sleep(500); // Египет
await click(195, 800); await sleep(1400); // ДАЛЕЕ
await click(288, 258); await sleep(700); // ЖЕНЩИНА
await shot('g_01_character_woman.png');
await wheel(520); await sleep(700);
// Карьера +4 (2.0), Финграмотность +2 (1.0), Устойчивость +2 (1.0) = 8 очков
for (let i = 0; i < 4; i++) { await click(346, 435); await sleep(250); }
for (let i = 0; i < 2; i++) { await click(346, 520); await sleep(250); }
for (let i = 0; i < 2; i++) { await click(346, 670); await sleep(250); }
await sleep(500);
await shot('g_02_skills_allocated.png');
await wheel(350); await sleep(700);
await shot('g_03_start_woman.png');
await click(195, 800); await sleep(2200); // НАЧАТЬ ИГРУ
await click(244, 818); await sleep(900); // вкладка НАВЫКИ
await shot('g_04_skills_tab.png');
return 'ok';
