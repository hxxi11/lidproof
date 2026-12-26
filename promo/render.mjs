// node render.mjs <timeline.json> stills 0.2,1.5,...   |   node render.mjs <timeline.json> video
import { createRequire } from 'module';
import http from 'http'; import fs from 'fs'; import path from 'path';
const { chromium } = createRequire('/opt/node22/lib/node_modules/')('playwright');
const [,, file, mode, arg] = process.argv, tl = JSON.parse(fs.readFileSync(file)), root = import.meta.dirname;
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.woff2': 'font/woff2' };
const server = http.createServer((q, r) => { const f = path.join(root, decodeURIComponent(q.url.split('?')[0])); if (!f.startsWith(root) || !fs.existsSync(f)) { r.writeHead(404); return r.end(); } r.writeHead(200, { 'content-type': types[path.extname(f)] || 'application/octet-stream' }); r.end(fs.readFileSync(f)); }).listen(0);
const out = path.join(root, 'out', mode === 'video' ? 'frames' : 'stills'); fs.mkdirSync(out, { recursive: true });
const times = mode === 'icon' ? [] : mode === 'video' ? Array.from({ length: Math.round(tl.duration * tl.fps) }, (_, i) => i / tl.fps) : arg.split(',').map(Number);
const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
if (mode === 'icon') { const p = await browser.newPage({ viewport: { width: 1024, height: 1024 } }); await p.goto(`http://localhost:${server.address().port}/index.html`); await p.evaluate(async t => { document.documentElement.style.background = 'transparent'; await window.ready; setTimeline(t); icon(); }, tl); await p.screenshot({ path: arg, omitBackground: true }); await browser.close(); process.exit(); }
let next = 0; const t0 = Date.now();
await Promise.all(Array.from({ length: mode === 'video' ? 4 : 2 }, async () => {
  const page = await browser.newPage({ viewport: { width: 1080, height: 1920 } });
  page.on('pageerror', e => console.log('PAGE ERROR', e.message)); page.on('console', m => m.type() === 'error' && console.log(m.text()));
  await page.goto(`http://localhost:${server.address().port}/index.html`); await page.evaluate(async t => { await window.ready; setTimeline(t); }, tl);
  while (next < times.length) { const i = next++; await page.evaluate(t => draw(t), times[i]);
    await page.screenshot({ path: path.join(out, String(i).padStart(4, '0') + '.jpg'), type: 'jpeg', quality: 96 });
    if (mode === 'video' && i % 100 === 0) console.log(i, '/', times.length, ((Date.now() - t0) / 1000).toFixed(0) + 's'); }
}));
if (mode === 'video') { const p = await browser.newPage({}); await p.goto(`http://localhost:${server.address().port}/index.html`); fs.writeFileSync(path.join(root, 'out/cues.json'), JSON.stringify(await p.evaluate(t => { setTimeline(t); return cues(); }, tl))); }
await browser.close(); server.close(); console.log('done', ((Date.now() - t0) / 1000).toFixed(1) + 's');
