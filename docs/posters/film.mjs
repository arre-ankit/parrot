// Pictures of the moving board, one per frame. node film.mjs <folder> <fps> <seconds> [scale]
import { spawn } from 'node:child_process'; import { createServer } from 'node:http';
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync, existsSync, rmSync } from 'node:fs'; import { tmpdir } from 'node:os'; import { join, dirname, basename, extname } from 'node:path'; import { fileURLToPath } from 'node:url';
const [out, fps, secs, scale = 1] = process.argv.slice(2), here = dirname(fileURLToPath(import.meta.url)), W = 2068, H = 1822; mkdirSync(out, { recursive: true });
const type = { '.html': 'text/html', '.css': 'text/css', '.js': 'text/javascript' };
const srv = createServer((q, r) => { const f = join(here, basename(q.url)); existsSync(f) && type[extname(f)] ? (r.setHeader('content-type', type[extname(f)]), r.end(readFileSync(f))) : (r.writeHead(404), r.end()); }); await new Promise(r => srv.listen(0, '127.0.0.1', r));
const dir = mkdtempSync(join(tmpdir(), 'film-')), bin = [process.env.CHROME, '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/Applications/Brave Browser.app/Contents/MacOS/Brave Browser', '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge'].find(p => p && existsSync(p));
const chrome = spawn(bin, ['--headless=new', '--user-data-dir=' + dir, '--remote-debugging-port=0', '--no-first-run', '--hide-scrollbars', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
const port = await new Promise(r => chrome.stderr.on('data', d => { const m = /127\.0\.0\.1:(\d+)\/devtools/.exec(d); if (m) r(m[1]); }));
const tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === 'page'), ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
let id = 0; const wait = {}; ws.onmessage = m => { const d = JSON.parse(m.data); if (wait[d.id]) wait[d.id](d.result); }; const send = (method, params = {}) => new Promise(r => { wait[++id] = r; ws.send(JSON.stringify({ id, method, params })); });
await send('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: Number(scale), mobile: false });
await send('Page.navigate', { url: `http://127.0.0.1:${srv.address().port}/board.html` }); await new Promise(r => setTimeout(r, 1500));
await send('Runtime.evaluate', { expression: 'document.fonts.ready.then(() => 1)', awaitPromise: true });
const n = Math.round(fps * secs);
for (let i = 0; i < n; i++) { await send('Runtime.evaluate', { expression: `draw(${i / fps}); new Promise(r => requestAnimationFrame(() => r(1)))`, awaitPromise: true }); const p = await send('Page.captureScreenshot', { format: 'png' }); writeFileSync(join(out, String(i).padStart(4, '0') + '.png'), Buffer.from(p.data, 'base64')); }
console.log(n + ' frames'); srv.close(); chrome.once('exit', () => { try { rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }); } catch {} process.exit(); }); chrome.kill();
