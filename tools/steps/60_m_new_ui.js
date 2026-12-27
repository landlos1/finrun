await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await sleep(9000);
await shot('n_01_home.png');
await click(195, 800); // ДАЛЕЕ
await sleep(1500);
await shot('n_02_character.png');
await click(288, 180); // ЖЕНЩИНА
await sleep(600);
await click(195, 800); // НАЧАТЬ ИГРУ
await sleep(2500);
await shot('n_03_board.png');
await click(195, 750); // БРОСИТЬ КУБИК
await sleep(1900);
await shot('n_04_card.png');
await click(195, 257); // первый вариант
await sleep(1400);
await shot('n_05_after_card.png');
await click(146, 818); // РЫНОК
await sleep(900);
await shot('n_06_market.png');
await click(244, 818); // НАВЫКИ
await sleep(900);
await shot('n_07_skills.png');
await click(106, 178); // Карьера +0.5
await sleep(1300);
await shot('n_08_after_study.png');
await click(341, 818); // ДНЕВНИК
await sleep(900);
await shot('n_09_diary.png');
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?demo=result&v=' + Date.now() });
await sleep(8500);
await shot('n_10_result.png');
return 'ok';
