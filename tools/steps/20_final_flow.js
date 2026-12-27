const click = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
};
await click(780, 525);
await sleep(2600);
await shot('fin_game.png');
await click(450, 489);
await shot('fin_dice_rolling.png');
await sleep(1300);
await shot('fin_after_roll.png');
return 'ok';
