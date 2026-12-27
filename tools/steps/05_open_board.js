const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
await click(28, 28);
await sleep(1400);
await click(630, 45);
await sleep(700);
await shot('fin_home_board_mode.png');
await click(660, 435);
await sleep(2600);
await shot('fin_board.png');
return 'ok';
