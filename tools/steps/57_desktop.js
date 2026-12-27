await send('Emulation.setDeviceMetricsOverride', { width: 1400, height: 900, deviceScaleFactor: 1, mobile: false });
await send('Page.navigate', { url: 'http://127.0.0.1:8791/?v=' + Date.now() });
await sleep(9000);
await shot('m_00_desktop.png');
return 'ok';
