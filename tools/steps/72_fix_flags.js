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
await shot('f_01_home_t1.png');
await click(149, 128); await sleep(700); await shot('f_02_home_t2.png');
await click(241, 128); await sleep(700); await shot('f_03_home_t3.png');
await click(334, 128); await sleep(700); await shot('f_04_home_t4.png');
await click(241, 128); await sleep(700); // снова уровень 3
await click(195, 318); await sleep(500); // Египет (вторая карточка)
await shot('f_05_home_egy.png');
await click(195, 800); await sleep(1400); // ДАЛЕЕ
await shot('f_06_character_m.png');
await click(288, 307); await sleep(700); // ЖЕНЩИНА
await shot('f_07_character_w.png');
await wheel(520); await sleep(700);
await shot('f_08_character_skills.png');
return 'ok';
