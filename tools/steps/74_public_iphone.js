await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
await send('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
await send('Emulation.setUserAgentOverride', {
  userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1',
  platform: 'iPhone',
});
const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
const wheel = async (dy) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseWheel', x: 195, y: 420, deltaX: 0, deltaY: dy });
};
await send('Page.navigate', { url: 'https://landlos1.github.io/finrun/?v=' + Date.now() });
const r = await waitFor("!!document.querySelector('flt-glass-pane, flutter-view')", 60000, 700);
await sleep(7000);
await shot('pub_01_home.png');
await click(195, 800); await sleep(1700); // ДАЛЕЕ
await shot('pub_02_character.png');
await click(288, 258); await sleep(800); // ЖЕНЩИНА
await shot('pub_03_character_woman.png');
await click(195, 800); await sleep(2800); // НАЧАТЬ ИГРУ
await shot('pub_04_board.png');
const title = await evalJs('document.title');
const href = await evalJs('location.href');
return { met: r.met, title, href };
