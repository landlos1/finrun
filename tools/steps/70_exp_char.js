await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await sleep(9000);
await click(195, 800); // ДАЛЕЕ
await sleep(1500);
await shot('x_01_character.png');
return 'ok';
