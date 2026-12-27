await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
const openBoard = async () => {
  await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
  await sleep(9000);
  await click(195, 800); // ДАЛЕЕ
  await sleep(1400);
  await click(290, 130); // ЖЕНЩИНА
  await sleep(600);
  await click(195, 780); // НАЧАТЬ ИГРУ
  await sleep(2400);
};
// 1) бросок → карточка события → выбор первого варианта
await openBoard();
await click(195, 748); // БРОСИТЬ КУБИК
await sleep(1800);
await shot('m_12_card.png');
await click(195, 245); // первый вариант
await sleep(1300);
await shot('m_13_after_card.png');
// 2) обучение: вкладка НАВЫКИ → ОБУЧАТЬСЯ → Карьера +1.0
await click(244, 818);
await sleep(900);
await click(195, 397);
await sleep(1300);
await click(264, 244);
await sleep(1500);
await shot('m_14_after_study.png');
return 'ok';
