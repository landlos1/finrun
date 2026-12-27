await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?demo=result&v=' + Date.now() });
await sleep(9000);
await shot('m_11_result.png');
return 'ok';
