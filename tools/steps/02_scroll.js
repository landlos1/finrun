await sleep(500);
await send('Input.dispatchMouseEvent', { type: 'mouseWheel', x: 700, y: 500, deltaX: 0, deltaY: 860 });
await sleep(1200);
await shot('fin_home_scroll.png');
return 'ok';
