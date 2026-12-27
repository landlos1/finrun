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
await click(195, 800); // ДАЛЕЕ
await sleep(1500);
await click(195, 160); // переключатель «Расширенные финансы»
await sleep(700);
await shot('x_02_character_on.png');
await click(195, 800); // НАЧАТЬ ИГРУ
await sleep(2500);
await shot('x_03_board_expanded.png');
await click(351, 818); // вкладка ОТЧЁТ
await sleep(1000);
await shot('x_04_report.png');
await wheel(560);
await sleep(700);
await shot('x_05_report_scroll1.png');
await wheel(560);
await sleep(700);
await shot('x_06_report_scroll2.png');
await wheel(640);
await sleep(700);
await shot('x_07_report_scroll3.png');
await wheel(640);
await sleep(700);
await shot('x_08_report_scroll4.png');
return 'ok';
