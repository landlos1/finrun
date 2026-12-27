await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await sleep(9000);
await click(195, 800);
await sleep(1400);
await click(290, 130);
await sleep(600);
await click(195, 780);
await sleep(2400);
// Рынок → кредит
await click(146, 818);
await sleep(800);
await click(195, 393);
await sleep(1300);
await shot('m_09_loan.png');
// закрыть диалог тапом вне
await click(8, 420);
await sleep(800);
// Навыки → обучение
await click(244, 818);
await sleep(800);
await click(195, 780);
await sleep(1300);
await shot('m_10_study.png');
return 'ok';
