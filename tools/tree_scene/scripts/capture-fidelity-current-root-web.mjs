import { readFileSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { createHash } from 'node:crypto';
import { resolve, extname } from 'node:path';
import { PNG } from 'pngjs';
import { chromium } from 'playwright';

const qa = 'build/qa/fidelity-execution-baseline/';
const interior = process.argv.includes('--interior');
const contour = process.argv.includes('--contour');
const toeDonor = process.argv.includes('--toe-donor');
const isolatedToe = process.argv.includes('--isolated-toe') || toeDonor;
if ([contour, interior, isolatedToe].filter(Boolean).length > 1) throw Error('每次只采一个根盘试件');
const output = qa + 'current-root-partition-' + (toeDonor ? 'toe-donor/' : isolatedToe ? 'isolated-toe/' : contour ? 'contour/' : interior ? 'interior/' : 'feather/');
const site = resolve(process.argv.slice(2).find(arg => !arg.startsWith('--')) ?? qa + 'latest-reference-comparison-web/build/web');
const raw = 'assets/source/magic_tree/fidelity_v1/raw/';
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const variants = new Map();
const shared = 'shared-wood-and-foliage';
const inputs = [
  { age: '1', id: 'mature', bundle: 'candidate', master: 'mature-reference-cutout-v1.png' },
  { age: '0.42', id: 'middle', bundle: 'middle', master: 'middle-reference-bridge-v1.png' },
].filter(item => !isolatedToe || item.id === 'middle');
for (const item of inputs) {
  item.prefix = '/assets/tree_fidelity_' + item.bundle + '/';
  const key = item.prefix + 'tree_art.json';
  const json = JSON.parse(readFileSync(site + key));
  const entry = json.pages.find(page => page.id === shared);
  const pageKey = item.prefix + entry.path;
  const pageBytes = readFileSync(site + pageKey);
  const masterBytes = readFileSync(raw + item.master);
  if (sha(pageBytes) !== entry.sha256 || sha(masterBytes) !== json.masterSha256) {
    throw Error(item.id + ' 源稿与四层清单不匹配');
  }
  const master = PNG.sync.read(masterBytes);
  const candidate = PNG.sync.read(readFileSync(output + item.id + '-diagnostic-page.png'));
  const page = PNG.sync.read(pageBytes);
  const [ox, oy] = json.sourceLayers.offsets[shared];
  let changed = 0;
  for (let y = 0; y < master.height; y++) for (let x = 0; x < master.width; x++) {
    const at = (y * master.width + x) * 4;
    const original = master.data.readUInt32LE(at);
    const revision = candidate.data.readUInt32LE(at);
    if (original === revision || ((original | revision) >>> 24) === 0) continue;
    if (x < ox || x >= ox + page.width || y < oy || y >= oy + page.height) {
      throw Error(item.id + ' 诊断像素越出共享页');
    }
    const dest = ((y - oy) * page.width + x - ox) * 4;
    const oldPage = page.data.readUInt32LE(dest);
    if (original !== oldPage && ((original | oldPage) >>> 24) !== 0) {
      throw Error(item.id + ' 诊断像素不属于共享页：' + [x, y, original, oldPage]);
    }
    page.data.writeUInt32LE(revision, dest);
    changed++;
  }
  if (!changed) throw Error(item.id + ' 诊断页没有差异');
  const bytes = PNG.sync.write(page);
  item.sharedKey = pageKey;
  item.sourcePixels = changed;
  entry.sha256 = sha(bytes);
  item.diagnosticSha256 = entry.sha256;
  variants.set(pageKey, bytes);
  variants.set(key, Buffer.from(JSON.stringify(json)));
}

const mime = { '.png':'image/png', '.js':'text/javascript', '.mjs':'text/javascript',
  '.json':'application/json', '.wasm':'application/wasm', '.html':'text/html', '.ttf':'font/ttf' };
const server = createServer((req, res) => {
  try {
    const url = new URL(req.url, 'http://localhost');
    const name = decodeURIComponent(url.pathname === '/' ? '/index.html' : url.pathname);
    const path = resolve(site, '.' + name);
    if (!path.startsWith(site + '\\') && !path.startsWith(site + '/')) return res.writeHead(403).end();
    const bytes = req.headers['x-root-diagnostic'] === 'yes' && variants.has(name)
      ? variants.get(name) : readFileSync(path);
    res.writeHead(200, { 'Content-Type': mime[extname(path)] ?? 'application/octet-stream',
      'Cache-Control': 'no-store', 'X-Source-Hash': sha(bytes) }).end(bytes);
  } catch {
    res.writeHead(404).end();
  }
});

await new Promise(ready => server.listen(0, '127.0.0.1', ready));
let browser;
const rows = [];
try {
  browser = await chromium.launch({ channel: 'chrome' });
  for (const item of inputs) for (const [width, height] of [[430, 932], [900, 1280]]) {
    for (const view of ['overview', 'reading']) {
      const screenshots = [];
      for (const diagnostic of [false, true]) {
        const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 3,
          serviceWorkers: 'block' });
        if (diagnostic) await page.route('**' + item.prefix + '*', route => route.continue({
          headers: { ...route.request().headers(), 'x-root-diagnostic': 'yes' },
        }));
        const errors = [];
        page.on('pageerror', err => errors.push(err.message));
        page.on('requestfailed', r => errors.push(r.url() + ' ' + r.failure()?.errorText));
        page.on('response', r => { if (!r.ok()) errors.push(r.status() + ' ' + r.url()); });
        page.on('console', msg => { if (msg.type() === 'error') errors.push(msg.text()); });
        try {
          const loaded = page.waitForResponse(r => new URL(r.url()).pathname === item.sharedKey && r.ok());
          await page.goto('http://127.0.0.1:' + server.address().port + '/?age=' + item.age +
            (view === 'reading' ? '&view=reading' : ''));
          const response = await loaded.catch(error => { throw Error(error.message + '\n' + errors.join('\n')); });
          if (diagnostic && (await response.allHeaders())['x-source-hash'] !== item.diagnosticSha256) {
            throw Error('未请求诊断共享页');
          }
          await page.waitForSelector('flutter-view', { state: 'attached' });
          await page.evaluate(() => document.fonts.ready.then(() => true));
          let previous;
          for (let i = 0; i < 12; i++) {
            await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
            const screenshot = await page.screenshot();
            if (i > 1 && screenshot.equals(previous)) {
              screenshots.push(PNG.sync.read(screenshot));
              writeFileSync(output + [item.id, width, view, diagnostic ? 'diagnostic' : 'rest'].join('-') + '.png', screenshot);
              break;
            }
            previous = screenshot;
          }
          if (errors.length) throw Error(errors.join('\n'));
        } finally {
          await page.close();
        }
      }
      if (screenshots.length !== 2) throw Error('截图未稳定');
      const [first, second] = screenshots;
      let changed = 0, peak = 0;
      const bounds = [first.width, first.height, 0, 0];
      for (let y = 0; y < first.height; y++) for (let x = 0; x < first.width; x++) {
        const at = (y * first.width + x) * 4;
        const delta = Math.max(...[0, 1, 2, 3].map(c => Math.abs(first.data[at+c] - second.data[at+c])));
        if (!delta) continue;
        changed++;
        peak = Math.max(peak, delta);
        bounds[0] = Math.min(bounds[0], x);
        bounds[1] = Math.min(bounds[1], y);
        bounds[2] = Math.max(bounds[2], x);
        bounds[3] = Math.max(bounds[3], y);
      }
      rows.push({ id: item.id, width, height, view, sourcePixels: item.sourcePixels,
        diagnosticSha256: item.diagnosticSha256, changed, peak, bounds: changed ? bounds : null });
      console.log(rows.at(-1));
    }
  }
  writeFileSync(output + 'flutter-review.json', JSON.stringify(rows, null, 2) + '\n');
} finally {
  await browser?.close();
  server.close();
}
