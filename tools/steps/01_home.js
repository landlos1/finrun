await send('Page.navigate', { url: 'http://127.0.0.1:8791/' });
await sleep(10000);
const info = await evalJs("JSON.stringify({w:innerWidth,h:innerHeight,title:document.title})");
await shot('fin_home.png');
return info;
