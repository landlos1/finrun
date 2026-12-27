await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await sleep(9000);
await click(195, 800); // ДАЛЕЕ
await sleep(1400);
await click(290, 130); // ЖЕНЩИНА
await sleep(600);
await click(195, 780); // НАЧАТЬ ИГРУ
await sleep(2400);
// вкладка РЫНОК
await click(146, 818);
await sleep(900);
await shot('m_06_market.png');
// вкладка НАВЫКИ
await click(244, 818);
await sleep(900);
await shot('m_07_skills.png');
// вкладка ДНЕВНИК
await click(341, 818);
await sleep(900);
await shot('m_08_diary.png');
return 'ok';
