// Captura determinística: pausa as animações CSS e avança currentTime quadro a quadro.
// uso: node record.js [M01 M02 ...]
const { chromium } = require('playwright-core');
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const VID = path.resolve(__dirname, '..');
const SRC = path.join(VID, 'src');
const FRAMES = path.join(VID, 'frames');
const FFMPEG = 'C:\\Users\\Administrador\\tools\\ffmpeg-9.0.2-essentials_build\\bin\\ffmpeg.exe';
const CHROME = 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const FPS = 30;

const JOBS = {
  M01: { name: 'logo', period: 8 },
  M02: { name: 'pix', period: 6 },
  M03: { name: 'selo', period: 6 },
  M04: { name: 'sorteio', period: 7 },
  M05: { name: 'premio', period: 6 },
  M06: { name: 'bilhete', period: 7 },
};

(async () => {
  const ids = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(JOBS);
  const browser = await chromium.launch({ executablePath: CHROME, headless: true });
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 3, reducedMotion: 'no-preference' });
  for (const id of ids) {
    const { name, period } = JOBS[id];
    const dir = path.join(FRAMES, id);
    fs.rmSync(dir, { recursive: true, force: true });
    fs.mkdirSync(dir, { recursive: true });
    const page = await ctx.newPage();
    await page.goto('file:///' + path.join(SRC, id + '.html').replace(/\\/g, '/'));
    await page.evaluate(() => document.fonts.ready);
    const info = await page.evaluate(() => {
      const anims = document.getAnimations();
      anims.forEach(a => a.pause());
      return { n: anims.length, fonts: [...document.fonts].map(f => `${f.family} ${f.weight} ${f.status}`) };
    });
    console.log(id, 'animações:', info.n, '| fontes:', info.fonts.join(', '));
    const total = Math.round(period * 2 * FPS);
    for (let i = 0; i < total; i++) {
      const t = (i * 1000) / FPS;
      await page.evaluate(t => { for (const a of document.getAnimations()) { a.pause(); a.currentTime = t; } }, t);
      await page.screenshot({ path: path.join(dir, `f${String(i).padStart(4, '0')}.png`), animations: 'allow', caret: 'initial' });
    }
    await page.close();
    const mp4 = path.join(VID, `${id}-${name}.mp4`);
    execFileSync(FFMPEG, ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(dir, 'f%04d.png'),
      '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '18', '-preset', 'slow', '-r', String(FPS), '-movflags', '+faststart', mp4]);
    const gif = path.join(VID, 'gif', `${id}-${name}.gif`);
    execFileSync(FFMPEG, ['-y', '-loglevel', 'error', '-i', mp4, '-filter_complex',
      'fps=15,scale=360:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle', gif]);
    console.log(id, 'ok', total, 'quadros ->', mp4);
  }
  await browser.close();
})().catch(e => { console.error(e); process.exit(1); });
