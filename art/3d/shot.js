const { chromium } = require('playwright');
(async () => {
  const [page_, out, w, h] = process.argv.slice(2);
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const p = await b.newPage({ viewport: { width: +w, height: +h }, deviceScaleFactor: 1 });
  p.on('console', m => { if (m.type() === 'error') console.log('console:', m.text()); });
  p.on('pageerror', e => console.log('pageerror:', e.message));
  await p.goto('http://localhost:8765/' + page_, { waitUntil: 'networkidle' });
  await p.waitForSelector('body[data-done="1"]', { timeout: 120000 });
  await p.locator('#art').screenshot({ path: out });
  await b.close();
})();
