const { chromium } = require('playwright-core');
const path = require('path');
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true });
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 1 });
  const p = await ctx.newPage();
  await p.goto(require('url').pathToFileURL(path.resolve(__dirname, '../src/M01.html')).href);
  await p.evaluate(() => document.fonts.ready);
  const ts = (process.argv[2] || '0.5,1.2,2.0,2.4,3.0,3.3,3.6,4.2,5.4,7.3').split(',').map(Number);
  for (const t of ts) {
    await p.evaluate(t => { for (const a of document.getAnimations()) { a.pause(); a.currentTime = t * 1000; } }, t);
    await p.screenshot({ path: path.resolve(__dirname, `../prev-${t}.png`) });
  }
  await b.close();
})();
