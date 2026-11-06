import { createServer } from 'node:http';
import { readFile, mkdir, writeFile } from 'node:fs/promises';
import { resolve, relative, extname, isAbsolute, join } from 'node:path';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { chromium } from 'playwright';
import { PNG } from 'pngjs';

// 仅服务指定的隔离构建，每轮新上下文，避免旧服务和 Service Worker 混入证据。
const [directory, destination, ...flags] = process.argv.slice(2);
if (!directory || !destination) throw Error('用法：node capture-fidelity-probe.mjs build-dir out-dir [--quick] [--both-filters | --high] [--build-id=编号] [--verify-only]');
const root = resolve(directory), out = resolve(destination), quick = flags.includes('--quick');
const filters = flags.includes('--high') ? ['high'] : quick && !flags.includes('--both-filters') ? ['medium'] : ['medium', 'high'];
await mkdir(out, { recursive: true });
const hash = bytes => createHash('sha256').update(bytes).digest('hex');
const buildId = flags.find(flag => flag.startsWith('--build-id='))?.slice(11) ?? null;
const entry = await readFile(join(root, 'main.dart.js'));
const entrySha256 = hash(entry);
if (buildId && !entry.includes(buildId)) throw Error('入口产物不包含指定构建编号');
const sourcePaths = {
  reference: 'assets/source/magic_tree/references/树形正视图.png',
  transparent: 'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png',
};

async function compareScreens(settings, images, folder) {
  await mkdir(folder, { recursive: true });
  let maskArgs = [];
  if (settings.source === 'reference') {
    const [width, height] = images.image.physicalSize;
    const [sourceWidth, sourceHeight] = settings.sourceSize;
    const scale = settings.view === 'one' ? 1 : Math.min(width / sourceWidth, height / sourceHeight) * (settings.view === 'near' ? 2 : 1);
    const left = (width - sourceWidth * scale) / 2, top = (height - sourceHeight * scale) / 2;
    const mask = new PNG({ width, height });
    // 比较不透明图内部；画布子像素裁切边仍计入全图指标和热图。
    for (let y = Math.max(0, Math.ceil(top)); y < Math.min(height, Math.floor(height - top)); y++) {
      for (let x = Math.max(0, Math.ceil(left)); x < Math.min(width, Math.floor(width - left)); x++) mask.data[(y * width + x) * 4 + 3] = 255;
    }
    const maskPath = join(folder, 'opaque-interior.png');
    await writeFile(maskPath, PNG.sync.write(mask));
    maskArgs = ['--foreground-mask', maskPath];
  }
  const results = {}, failures = [];
  for (const mode of Object.keys(images).filter(mode => mode !== 'image')) {
    const target = join(folder, 'compare-' + mode);
    const run = spawnSync(process.execPath, [resolve('tools/tree_scene/scripts/compare-fidelity-png.mjs'), images.image.path, images[mode].path,
      '--out', target, '--max-error', '2', '--p99-error', '1', '--max-contour-error', '1', ...maskArgs], { encoding: 'utf8' });
    results[mode] = JSON.parse(await readFile(join(target, 'result.json'), 'utf8'));
    if (run.status !== (['uvNegative', 'currentFilter'].includes(mode) ? 1 : 0)) failures.push(mode);
  }
  return { results, failures };
}

function assetsMatch(served, sourcePath, sha256) {
  const encodedPath = sourcePath.split('/').map(encodeURIComponent).join('/');
  return served.get('main.dart.js') === entrySha256 &&
    (served.get('assets/' + sourcePath) ?? served.get('assets/' + encodedPath)) === sha256;
}

if (flags.includes('--verify-only')) {
  const recorded = JSON.parse(await readFile(join(out, 'result.json'), 'utf8'));
  if (recorded.entrySha256 !== entrySha256 || recorded.buildId !== buildId) throw Error('待复核记录与当前构建不一致');
  const originalErrors = recorded.errors;
  const errors = originalErrors.filter(error => !error.startsWith('对照结论不符：') && !error.startsWith('实际服务入口或素材与冻结输入不一致：'));
  const files = new Map(recorded.servedFiles.map(({ path, sha256 }) => [path, sha256]));
  for (const record of recorded.records) {
    for (const image of Object.values(record.images)) if (hash(await readFile(image.path)) !== image.sha256) throw Error('截图哈希变化：' + image.path);
    if (!assetsMatch(files, record.sourcePath, record.sourceSha256) || hash(await readFile(record.sourcePath)) !== record.sourceSha256) {
      errors.push('实际服务素材与冻结输入不一致：' + record.sourcePath);
    }
    const id = [record.dpr, record.source, record.background, record.view, record.filter].join('-');
    const comparison = await compareScreens(record, record.images, join(out, 'verified', id));
    record.comparisons = comparison.results;
    errors.push(...comparison.failures.map(mode => '对照结论不符：' + id + '/' + mode));
  }
  await writeFile(join(out, 'verified-result.json'), JSON.stringify({ ...recorded, originalErrors, errors, passed: errors.length === 0 }, null, 2));
  console.log(`已复核 ${recorded.records.length} 组原始截图，异常 ${errors.length} 项`);
  process.exit(errors.length ? 1 : 0);
}

const served = new Map();
const server = createServer(async (request, response) => {
  try {
    const path = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
    const file = resolve(root, '.' + (path === '/' ? '/index.html' : path));
    const part = relative(root, file);
    if (part.startsWith('..') || isAbsolute(part)) { response.writeHead(403).end(); return; }
    const data = await readFile(file);
    served.set(part.replaceAll('\\', '/'), hash(data));
    const mime = { '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm',
      '.json': 'application/json', '.html': 'text/html', '.png': 'image/png', '.ttf': 'font/ttf' };
    response.writeHead(200, { 'Content-Type': mime[extname(file)] ?? 'application/octet-stream', 'Cache-Control': 'no-store' });
    response.end(data);
  } catch { response.writeHead(404).end(); }
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const url = `http://127.0.0.1:${server.address().port}/`;
let browser;
const records = [], errors = [];
try {
  browser = await chromium.launch({ executablePath: 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: true });
  const cases = [];
  for (const dpr of quick ? [1] : [1, 3])
    for (const source of ['reference', 'transparent'])
      for (const background of quick ? ['parchment'] : ['black', 'white', 'parchment'])
        for (const view of quick ? ['overview'] : ['one', 'overview', 'near'])
          for (const filter of filters) cases.push({ dpr, source, background, view, filter });
  for (const settings of cases) {
    const context = await browser.newContext({ viewport: { width: 430, height: 932 }, deviceScaleFactor: settings.dpr, serviceWorkers: 'block' });
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    const external = new Set();
    page.on('request', request => { if (!request.url().startsWith(url) && !request.url().startsWith('data:') && !request.url().startsWith('blob:')) external.add(request.url()); });
    const id = Object.values(settings).join('-');
    const folder = join(out, id); await mkdir(folder, { recursive: true });
    const modes = ['image', 'canvas', 'mesh'];
    if (quick && settings.source === 'transparent') modes.push('currentFilter', 'uvNegative');
    const images = {};
    for (const mode of modes) {
      const query = new URLSearchParams({ ...settings, mode: mode === 'uvNegative' ? 'mesh' : mode, capture: '1', uvOffset: mode === 'uvNegative' ? '1' : '0' });
      await page.goto(url + '?' + query, { waitUntil: 'networkidle' });
      await page.locator('canvas').first().waitFor({ state: 'visible', timeout: 30000 });
      // 启动封面在 Flutter 第一帧后仍覆盖 2.2 秒；canvas 可见不代表树已可见。
      await page.locator('#app_boot_cover').waitFor({ state: 'detached', timeout: 30000 });
      await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
      let bytes = await page.screenshot();
      // 排除加载指示器或尚未提交的帧，稳定截图后仍检查实体像素数。
      for (let attempt = 0; attempt < 10; attempt++) {
        await page.waitForTimeout(100);
        const next = await page.screenshot();
        if (hash(bytes) === hash(next)) { bytes = next; break; }
        bytes = next;
        if (attempt === 9) throw Error('画面未稳定：' + id + '/' + mode);
      }
      const png = PNG.sync.read(bytes);
      const background = settings.background === 'black' ? [0, 0, 0] : settings.background === 'white' ? [255, 255, 255] : [250, 245, 235];
      let foreground = 0, minX = png.width, minY = png.height, maxX = 0, maxY = 0;
      for (let i = 0; i < png.data.length; i += 4) {
        if (!background.some((value, c) => Math.abs(value - png.data[i+c]) > 3)) continue;
        foreground++;
        const x = (i / 4) % png.width, y = Math.floor(i / 4 / png.width);
        minX = Math.min(minX, x); minY = Math.min(minY, y);
        maxX = Math.max(maxX, x); maxY = Math.max(maxY, y);
      }
      if (foreground < png.width * png.height * .02) throw Error('图像尚未绘制或为空：' + id);
      const path = join(folder, mode + '.png'); await writeFile(path, bytes);
      images[mode] = { path, sha256: hash(bytes), physicalSize: [png.width, png.height], foregroundBounds: [minX, minY, maxX, maxY] };
      // 成熟透明母稿实体包络接近正方形；全景不应被视口的紧约束拉成长条。
      if (settings.source === 'transparent' && settings.view === 'overview' && mode === 'image') {
        const aspect = (maxX - minX + 1) / (maxY - minY + 1);
        if (aspect < .9 || aspect > 1.1) errors.push('全景母稿实体包络未等比：' + id);
      }
    }
    const gpu = await page.evaluate(() => {
      const gl = document.createElement('canvas').getContext('webgl2');
      const debug = gl?.getExtension('WEBGL_debug_renderer_info');
      return gl && debug ? gl.getParameter(debug.UNMASKED_RENDERER_WEBGL) : 'unknown';
    });
    const sourcePath = sourcePaths[settings.source];
    const source = await readFile(sourcePath);
    const sourcePng = PNG.sync.read(source);
    const sourceSha256 = hash(source);
    const sourceSize = [sourcePng.width, sourcePng.height];
    if (!assetsMatch(served, sourcePath, sourceSha256)) {
      errors.push('实际服务入口或素材与冻结输入不一致：' + id);
    }
    const comparison = await compareScreens({ ...settings, sourceSize }, images, folder);
    errors.push(...comparison.failures.map(mode => '对照结论不符：' + id + '/' + mode));
    records.push({ ...settings, logicalViewport: [430, 932], environmentKind: 'desktop_chrome_mobile_viewport', gpu,
      renderer: served.has('canvaskit/chromium/canvaskit.wasm') ? 'CanvasKit chromium' : 'CanvasKit', images, comparisons: comparison.results,
      sourcePath, sourceSha256, sourceSize, externalRequests: [...external] });
    await context.close();
    await writeFile(join(out, 'progress.json'), JSON.stringify({ done: records.length, total: cases.length, errors }, null, 2));
    console.log(`已采集 ${records.length}/${cases.length}：${id}`);
  }
  const result = { buildDirectory: root, buildId, entrySha256, url, browser: browser.version(), quick, records, errors,
    servedFiles: [...served].map(([path, sha256]) => ({ path, sha256 })),
    note: '有底截图只检查合成颜色；alpha轮廓另由Flutter透明输出验证。本记录不代表实体手机或性能。', passed: errors.length === 0 };
  await writeFile(join(out, 'result.json'), JSON.stringify(result, null, 2));
  if (errors.length) process.exitCode = 1;
} finally {
  await browser?.close();
  await new Promise(resolve => server.close(resolve));
}
