import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, isAbsolute, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';
import { PNG } from 'pngjs';
import { fidelityHash as hash, stageFidelityCandidate } from './stage-fidelity-candidate.mjs';

const workspace = fileURLToPath(new URL('../../../', import.meta.url));
const registered = process.argv.includes('--registered');
const brightRoots = process.argv.includes('--bright-roots');
const rootMaterial = process.argv.includes('--root-material');
if (brightRoots && !registered) throw Error('亮面候选需要 --registered');
if (rootMaterial && (!registered || brightRoots)) throw Error('根部材质候选需要 --registered 且单独采集');
const candidate = rootMaterial ? '-master-material-hole-linear'
  : brightRoots ? '-dual-bright-root' : registered ? '-registered' : '';
const glow = process.argv.includes('--root-glow');
const debugOverlay = process.argv.includes('--debug-overlay');
const comparison = process.argv.includes('--compare-master') ? 'master'
  : process.argv.includes('--compare-layers') ? 'layers' : '';
const nativeSize = process.argv.includes('--native-size');
const dpr = nativeSize || process.argv.includes('--dpr1') ? 1 : 3;
const tone = process.argv.includes('--on-black') ? 'black'
  : process.argv.includes('--on-white') ? 'white' : '';
const backdrop = tone === 'black' ? [0, 0, 0] : tone === 'white' ? [255, 255, 255] : [245, 234, 208];
const upper = process.argv.includes('--upper-chapter') ? 'upper-chapter'
  : process.argv.includes('--upper-section') ? 'upper-section' : '';
const source = resolve(workspace, 'build/qa/fidelity-execution-baseline',
  'static-art-candidate' + candidate, 'tree_art.json');
const site = resolve(workspace, 'build/tree-fidelity-candidate');
const out = resolve(workspace, 'build/qa/fidelity-execution-baseline',
  'candidate-web' + candidate + (dpr === 1 ? '-dpr1' : '') +
  (upper ? '-' + upper : '') + (tone ? '-' + tone : '') + (comparison ? '-compare-' + comparison : '') +
  (glow ? '-root-glow' : '') + (debugOverlay ? '-debug' : '') + (nativeSize ? '-native-size' : ''));
const reading = upper || process.argv.includes('--reading');
if (nativeSize && (!comparison || reading || glow || debugOverlay)) {
  throw Error('原尺寸采集只用于无微光、无调试标记、无阅读缩放的母稿和分层对照');
}
if (comparison && debugOverlay) throw Error('母稿同源对照不显示枝牌调试标记');
const bundle = 'tree_fidelity_candidate';
const target = resolve(site, 'assets', bundle);
const master = resolve(workspace, 'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png');
await readFile(resolve(site, 'main.dart.js'));
await mkdir(out, { recursive: true });

const { asset, manifestSha256 } = await stageFidelityCandidate(source, target, master);
const detailIds = new Set((asset.readingDetail ?? []).map(tile => tile.id));
const wideIds = new Set((asset.readingDetailWide ?? []).map(tile => tile.id));
const tileRects = new Map([...(asset.readingDetail ?? []), ...(asset.readingDetailWide ?? [])]
  .map(tile => ['assets/' + bundle + '/' + tile.id + '.png', tile.rect]));
const variants = new Map();
const expected = new Map();
for (const page of asset.pages) {
  const key = 'assets/' + bundle + '/' + page.path;
  expected.set(key, page.sha256);
  variants.set(key, wideIds.has(page.id) ? 'wide' : detailIds.has(page.id) ? 'standard' : 'base');
}
expected.set('assets/' + bundle + '/tree_art.json', manifestSha256);
if (comparison === 'master') {
  expected.set('assets/assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png', asset.masterSha256);
}

const served = new Map();
function requiredAssets(width, height, variant) {
  const scale = 2 * width / asset.canvas[0];
  const [cx, cy] = upper === 'upper-chapter' ? [220, 565] : upper === 'upper-section' ? [1030, 670] : [587, 912];
  const left = cx - width / (2 * scale);
  const top = cy - height * .58 / scale;
  return [...expected].filter(([path]) => {
    if (!variants.has(path) || variants.get(path) === 'base') return true;
    if (variants.get(path) !== variant) return false;
    const [x, y, w, h] = tileRects.get(path);
    return x + w > left - 1 && x < left + width / scale + 1 &&
      y + h > top - 1 && y < top + height / scale + 1;
  });
}

function matchingResponses(required) {
  return served.size === required.length &&
    required.every(([path, sha]) => served.get(path) === sha);
}

const media = { '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json',
  '.html': 'text/html', '.png': 'image/png', '.ttf': 'font/ttf' };
const server = createServer(async (request, response) => {
  try {
    const pathname = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
    const path = resolve(site, '.' + (pathname === '/' ? '/index.html' : pathname));
    const local = relative(site, path);
    if (local.startsWith('..') || isAbsolute(local)) {
      response.writeHead(403).end();
      return;
    }
    const bytes = await readFile(path);
    const key = local.replaceAll('\\', '/');
    if (expected.has(key)) served.set(key, hash(bytes));
    response.writeHead(200, { 'Content-Type': media[extname(path)] ?? 'application/octet-stream',
      'Cache-Control': 'no-store' }).end(bytes);
  } catch {
    response.writeHead(404).end();
  }
});

await new Promise(ready => server.listen(0, '127.0.0.1', ready));
const url = 'http://127.0.0.1:' + server.address().port + '/';
let browser;
try {
  const records = [];
  let resize;
  const viewports = nativeSize ? [asset.canvas] : [[360, 800], [430, 932], [900, 1280]];
  for (const [width, height] of viewports) {
    served.clear();
    browser = await chromium.launch({ channel: 'chrome' });
    const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: dpr, serviceWorkers: 'block' });
    try {
      const page = await context.newPage();
      const errors = [];
      page.on('pageerror', error => errors.push(error.message));
      page.on('console', message => { if (message.type() === 'error' || message.text().includes('魔树候选资产加载失败')) errors.push(message.text()); });
      page.on('requestfailed', request => errors.push(request.failure()?.errorText + ' ' + request.url()));
      const query = new URLSearchParams();
      if (reading) query.set('view', upper || 'reading');
      if (tone) query.set('background', tone);
      if (comparison) query.set('compare', comparison);
      if (glow) query.set('glow', 'on');
      if (debugOverlay) query.set('debug', 'on');
      await page.goto(url + (query.size ? '?' + query : ''));
      const variant = reading && !comparison ? (width * dpr > 1290 ? 'wide' : 'standard') : 'base';
      try {
        await page.waitForSelector('flutter-view, flt-glass-pane', { state: 'attached', timeout: 12000 });
        await page.waitForSelector('#app_boot_cover', { state: 'detached', timeout: 12000 });
      } catch {
        throw Error(JSON.stringify({ errors, served: [...served.keys()], body: (await page.locator('body').innerText()).slice(0, 300) }));
      }
      let previousShape, stable = 0, screenshot, bounds, solidColor;
      for (let attempt = 0; attempt < 45 && stable < 2; attempt++) {
        screenshot = await page.screenshot();
        const image = PNG.sync.read(screenshot);
        bounds = [image.width, image.height, 0, 0];
        solidColor = 0;
        for (let y = 0; y < image.height; y++) for (let x = 0; x < image.width; x++) {
          const i = (y * image.width + x) * 4;
          if (tone === 'black' ? Math.max(image.data[i], image.data[i + 1], image.data[i + 2]) < 28
            : image.data[i] > 175 || image.data[i + 1] > 170 || image.data[i + 2] > 135) continue;
          solidColor++;
          bounds = [Math.min(bounds[0], x), Math.min(bounds[1], y), Math.max(bounds[2], x), Math.max(bounds[3], y)];
        }
        const shape = [solidColor, ...bounds];
        const hasBackdrop = [0, image.width - 1, (image.height - 1) * image.width, image.width * image.height - 1]
          .some(pixel => backdrop.every((value, c) => image.data[pixel * 4 + c] === value));
        const hasTreeBounds = upper ? hasBackdrop && bounds[2] - bounds[0] >= width * dpr * .36
          && bounds[3] - bounds[1] >= width * dpr * .65
          : bounds[2] - bounds[0] >= width * dpr * .8
          && bounds[3] - bounds[1] >= width * dpr * (2.3 / 3)
          && (reading ? bounds[3] < image.height - 10 * dpr / 3 : bounds[3] - bounds[1] < width * dpr);
        if ((!nativeSize || hasBackdrop) && hasTreeBounds && solidColor > image.width * image.height / 18 && previousShape
          && shape.every((value, i) => Math.abs(value - previousShape[i]) <= (i === 0 ? 30 : 1))) stable++;
        else stable = 0;
        previousShape = shape;
      }
      if (stable < 2 || errors.length) {
        await writeFile(resolve(out, (reading ? '阅读异常-' : '异常-') + width + '.png'), screenshot);
        throw Error(JSON.stringify({ width, stable, errors, bounds, solidColor, served: served.size }));
      }
      const required = requiredAssets(width, height, variant);
      if (!matchingResponses(required)) {
        throw Error('实际响应的资产集合或哈希不符 ' + JSON.stringify([...served.keys()]));
      }
      await writeFile(resolve(out, (reading ? '阅读-' : '全景-') + width + '.png'), screenshot);
      records.push({ viewport: [width, height], dpr, bounds, variant, served: Object.fromEntries(served), screenshotSha256: hash(screenshot) });
      if (!tone && !upper && variant === 'wide' && width === 900) {
        const newHeight = 1600;
        const next = requiredAssets(width, newHeight, variant);
        served.clear();
        await page.setViewportSize({ width, height: newHeight });
        for (let attempt = 0; attempt < 60 && !matchingResponses(next) && !errors.length; attempt++) {
          await page.waitForTimeout(250);
        }
        if (!matchingResponses(next) || errors.length) {
          throw Error(JSON.stringify({ resize: [width, newHeight], responses: served.size, expected: next.length, errors }));
        }
        resize = { viewport: [width, newHeight], dpr, served: Object.fromEntries(served) };
      }
    } finally {
      await context.close();
      await browser.close();
      browser = undefined;
    }
  }
  const report = { masterSha256: asset.masterSha256, pages: asset.pages.length, bundle: Object.fromEntries(expected), records, resize };
  await writeFile(resolve(out, reading ? 'reading-report.json' : 'report.json'), JSON.stringify(report, null, 2) + '\n');
  console.log(JSON.stringify(records.map(({ served, ...record }) => ({
    ...record, responses: Object.keys(served).length,
  }))));
} finally {
  await browser?.close();
  await new Promise(done => server.close(done));
}
