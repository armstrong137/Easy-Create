import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { PNG } from 'pngjs';
import { chromium } from 'playwright';
import { fileURLToPath } from 'node:url';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const localUnderpaint = process.argv.includes('--underpaint-local');
const middle = process.argv.includes('--middle');
const output = new URL(`../../../build/qa/fidelity-execution-baseline/visible-layers${middle ? '-middle' : localUnderpaint ? '-local' : ''}/`, import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const visible = middle ? layout.middleVisibleSource : layout.visibleSource;
const entry = middle ? JSON.parse(readFileSync(new URL('manifest.json', root))).sources
  .find(record => record.path === visible.sourcePath) : null;
const masterSha256 = entry?.sha256 ?? layout.masterSha256;
const bytes = readFileSync(new URL(visible.sourcePath, root));
const checkUnderpaint = localUnderpaint || process.argv.includes('--underpaint');
if (middle && checkUnderpaint) throw Error('成熟隐藏供体不可套用中龄画布');
const sha256 = data => createHash('sha256').update(data).digest('hex');
if (sha256(bytes) !== masterSha256) throw Error('母稿哈希不符');
const master = PNG.sync.read(bytes);
const { width, height } = master;
const canvas = entry ? [entry.width, entry.height] : layout.canvas;
if (width !== canvas[0] || height !== canvas[1]) throw Error('母稿尺寸不符');

function readDonor(entry) {
  const source = readFileSync(new URL(entry.path, root));
  if (sha256(source) !== entry.sha256) throw Error('隐藏供体哈希不符：' + entry.path);
  return source;
}

function localDonorAtlas(sources) {
  const atlas = new PNG({ width, height });
  const drafts = layout.hiddenExtension;
  const sourceRecords = [];
  for (const draft of [drafts.crownShoulderDraft, drafts.frontRightShoulderDraft,
    drafts.rearRightShoulderDraft, drafts.middleCrownFoliageDraft]) {
    const entry = sources.find(item => item.path === draft.source);
    if (!entry) throw Error('隐藏供体未登记：' + draft.source);
    if (draft.restOpacity !== 0) throw Error('隐藏供体原位权重须为零：' + draft.source);
    const donor = PNG.sync.read(readDonor(entry));
    const [left, top, w, h] = draft.referenceRect;
    if (![left, top, w, h].every(Number.isInteger) || left < 0 || top < 0 ||
        w <= 0 || h <= 0 || left + w > width || top + h > height ||
        donor.width < w || donor.height < h) throw Error('隐藏供体裁区无效：' + draft.source);
    const window = draft.reviewWindow;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const i = ((top + y) * width + left + x) * 4;
      if (window) {
        // 后方叶层只补原木质供体缺口，并排除原始负空间。
        if (left + x < window[0] || top + y < window[1] || left + x >= window[2] ||
            top + y >= window[3] || atlas.data[i + 3] >= 128 || master.data[i + 3] < 128) continue;
        const u = Math.floor((x + .5) * donor.width / w);
        const v = Math.floor((y + .5) * donor.height / h);
        const from = (v * donor.width + u) * 4;
        if (donor.data[from + 3] >= 128) donor.data.copy(atlas.data, i, from, from + 4);
        continue;
      }
      const u0 = Math.floor(x * donor.width / w), u1 = Math.floor((x + 1) * donor.width / w);
      const v0 = Math.floor(y * donor.height / h), v1 = Math.floor((y + 1) * donor.height / h);
      for (let c = 0; c < 4; c++) {
        let sum = 0;
        for (let v = v0; v < v1; v++) for (let u = u0; u < u1; u++) {
          sum += donor.data[(v * donor.width + u) * 4 + c];
        }
        atlas.data[i + c] = Math.round(sum / ((u1 - u0) * (v1 - v0)));
      }
    }
    sourceRecords.push({ path: entry.path, sha256: entry.sha256, referenceRect: draft.referenceRect });
  }
  return { atlas: PNG.sync.write(atlas), sourceRecords };
}

const [shared, ...parts] = visible.regions;
if (shared.coverage !== 'remainder') throw Error('共享域须接收剩余像素');
const layers = [shared, ...parts].map(region => ({
  ...region, owned: 0, visible: 0, png: new PNG({ width, height }),
}));
const drawOrder = ['rear', 'shared', 'middle', 'front'].map(role => {
  const layer = layers.find(region => region.layer === role);
  if (!layer) throw Error('缺少冠层角色 ' + role);
  return layer.id;
});
const owners = new Uint8Array(width * height);

function contains(polygon, x, y) {
  let inside = false;
  for (let i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    const [ax, ay] = polygon[i];
    const [bx, by] = polygon[j];
    const cross = (x - ax) * (by - ay) - (y - ay) * (bx - ax);
    if (cross === 0 && x >= Math.min(ax, bx) && x <= Math.max(ax, bx)
      && y >= Math.min(ay, by) && y <= Math.max(ay, by)) return true;
    if ((ay > y) !== (by > y) && x < ax + (bx - ax) * (y - ay) / (by - ay)) inside = !inside;
  }
  return inside;
}

for (let y = 0; y < height; y++) {
  for (let x = 0; x < width; x++) {
    let owner = 0;
    for (const [index, part] of parts.entries()) {
      if (!contains(part.polygon, x + 0.5, y + 0.5)) continue;
      if (owner) throw Error('候选分区重叠于 ' + x + ',' + y);
      owner = index + 1;
    }
    const offset = 4 * (y * width + x);
    owners[offset / 4] = owner;
    const layer = layers[owner];
    layer.owned++;
    if (master.data[offset + 3]) layer.visible++;
    layer.png.data.writeUInt32LE(master.data.readUInt32LE(offset), offset);
  }
}

mkdirSync(output, { recursive: true });
const composed = new PNG({ width, height });
const regions = [];
for (const [index, layer] of layers.entries()) {
  const path = new URL(layer.id + '.png', output);
  writeFileSync(path, PNG.sync.write(layer.png));
  const decodedBytes = readFileSync(path);
  const decoded = PNG.sync.read(decodedBytes);
  for (let pixel = 0; pixel < owners.length; pixel++) {
    const offset = pixel * 4;
    const rgba = decoded.data.readUInt32LE(offset);
    if (owners[pixel] === index) composed.data.writeUInt32LE(rgba, offset);
    else if (rgba) throw Error(layer.id + ' 在自身分区外含像素');
  }
  regions.push({
    id: layer.id, layer: layer.layer, owned: layer.owned, visible: layer.visible,
    assetSha256: sha256(decodedBytes),
  });
}
if (!composed.data.equals(master.data)) throw Error('四层原位重合与母稿不同');
writeFileSync(new URL('composed.png', output), PNG.sync.write(composed));
const browser = await chromium.launch({ channel: 'chrome' });
let browserChecks, movedChecks, donorSources;
try {
  const page = await browser.newPage();
  const assets = new Map([['master', bytes], ...layers.map(layer => [
    layer.id, readFileSync(new URL(layer.id + '.png', output)),
  ])]);
  if (checkUnderpaint) {
    const manifest = JSON.parse(readFileSync(new URL('manifest.json', root)));
    if (localUnderpaint) {
      const { atlas, sourceRecords } = localDonorAtlas(manifest.sources);
      donorSources = sourceRecords;
      assets.set('underpaint', atlas);
    } else {
      const donor = manifest.sources.find(asset => asset.id === 'wood-hidden-source-v1');
      assets.set('underpaint', readDonor(donor));
    }
  }
  await page.route('https://layers.invalid/**', route => route.fulfill({
    contentType: 'image/png',
    headers: { 'access-control-allow-origin': '*' },
    body: assets.get(new URL(route.request().url()).pathname.slice(1)),
  }));
  ({ browserChecks, movedChecks } = await page.evaluate(async ({ width, height, ids, candidates, checkUnderpaint }) => {
    const load = async name => {
      const image = new Image();
      image.crossOrigin = 'anonymous';
      image.src = 'https://layers.invalid/' + name;
      await image.decode();
      return image;
    };
    function surface(w, h) {
      const canvas = document.createElement('canvas');
      canvas.width = w;
      canvas.height = h;
      return canvas.getContext('2d', { willReadFrequently: true });
    }
    const [source, ...parts] = await Promise.all(['master', ...ids].map(load));
    const normalizedSource = surface(width, height);
    normalizedSource.drawImage(source, 0, 0);
    const merged = surface(width, height);
    for (const part of parts) merged.drawImage(part, 0, 0);
    const browserChecks = [width, 430, 1290].map(size => {
      const pixels = image => {
        const projectedHeight = Math.round(size * height / width);
        const ctx = surface(size, projectedHeight);
        ctx.imageSmoothingQuality = 'high';
        ctx.drawImage(image, 0, 0, size, projectedHeight);
        return new Uint32Array(ctx.getImageData(0, 0, size, projectedHeight).data.buffer);
      };
      const actual = pixels(merged.canvas);
      const expected = pixels(normalizedSource.canvas);
      let changed = 0;
      for (let i = 0; i < actual.length; i++) if (actual[i] !== expected[i]) changed++;
      const directImage = pixels(source);
      let directImageChanged = 0;
      for (let i = 0; i < actual.length; i++) if (actual[i] !== directImage[i]) directImageChanged++;
      return { size, changed, directImageChanged };
    });
    let donorContext;
    if (checkUnderpaint) {
      const donor = await load('underpaint');
      if (donor.width !== width || donor.height !== height) throw Error('隐藏木质稿与母稿画幅不同');
      donorContext = surface(width, height);
      donorContext.drawImage(donor, 0, 0);
    }
    const sheet = surface(checkUnderpaint ? 1200 : 900, candidates.length * 300);
    const movedChecks = candidates.map(({ id, polygon, shift }, row) => {
      const [dx, dy] = shift;
      const [xs, ys] = [0, 1].map(axis => polygon.map(point => point[axis]));
      const left = Math.max(0, Math.min(...xs) - 35);
      const top = Math.max(0, Math.min(...ys) - 35);
      const cropWidth = Math.min(width, Math.max(...xs) + 35) - left;
      const cropHeight = Math.min(height, Math.max(...ys) + 35) - top;
      const copy = surface(cropWidth, cropHeight);
      for (const [index, part] of parts.entries()) {
        const moves = ids[index] === id;
        copy.drawImage(part, -left + (moves ? dx : 0), -top + (moves ? dy : 0));
      }
      const before = normalizedSource.getImageData(left, top, cropWidth, cropHeight).data;
      const after = copy.getImageData(0, 0, cropWidth, cropHeight).data;
      const trial = donorContext ? copy.getImageData(0, 0, cropWidth, cropHeight) : null;
      const donor = donorContext?.getImageData(left, top, cropWidth, cropHeight).data;
      const marked = surface(cropWidth, cropHeight);
      marked.drawImage(source, -left, -top);
      const inside = new Path2D('M' + polygon.join('L') + 'Z');
      let exposed = 0, exposedTouchingRetained = 0;
      let donorPixels = 0, donorWouldFillOriginalOpenings = 0, boundaryColorSum = 0;
      for (let y = 1; y < cropHeight - 1; y++) {
        for (let x = 1; x < cropWidth - 1; x++) {
          const pixel = y * cropWidth + x;
          if (donor?.[4 * pixel + 3] >= 128 && before[4 * pixel + 3] < 8) {
            donorWouldFillOriginalOpenings++;
          }
          if (before[4 * pixel + 3] < 128 || after[4 * pixel + 3] >= 8) continue;
          exposed++;
          const retained = [-cropWidth, cropWidth, -1, 1].filter(delta => {
            const neighbor = pixel + delta;
            return before[4 * neighbor + 3] >= 128 &&
              !marked.isPointInPath(inside, left + neighbor % cropWidth + 0.5, top + Math.floor(neighbor / cropWidth) + 0.5);
          });
          const touchesRetained = retained.length > 0;
          if (touchesRetained) exposedTouchingRetained++;
          if (touchesRetained && donor?.[4 * pixel + 3] >= 128) {
            donorPixels++;
            trial.data.set(donor.subarray(4 * pixel, 4 * pixel + 4), 4 * pixel);
            boundaryColorSum += Math.min(...retained.map(delta => [0, 1, 2].reduce((sum, c) =>
              sum + Math.abs(donor[4 * pixel + c] - before[4 * (pixel + delta) + c]), 0) / 3));
          }
          marked.fillStyle = touchesRetained ? '#ff00b8' : '#f9c400a0';
          marked.fillRect(x, y, 1, 1);
        }
      }
      marked.save();
      marked.translate(-left, -top);
      marked.strokeStyle = '#21dbff';
      marked.stroke(inside);
      marked.restore();
      const originalCrop = surface(cropWidth, cropHeight);
      originalCrop.drawImage(source, -left, -top);
      const scale = Math.min(290 / cropWidth, 285 / cropHeight);
      const columns = [originalCrop, copy, marked];
      if (trial) {
        let trialChanged = 0;
        for (let offset = 0; offset < trial.data.length; offset += 4) {
          if (trial.data.subarray(offset, offset + 4).every((value, c) => value === after[offset + c])) continue;
          if (before[offset + 3] < 128 || after[offset + 3] >= 8) {
            throw Error(id + ' 供体覆盖了原负空间或未露底区域');
          }
          trialChanged++;
        }
        if (trialChanged !== donorPixels) throw Error(id + ' 供体差分计数不符');
        const candidate = surface(cropWidth, cropHeight);
        candidate.putImageData(trial, 0, 0);
        columns.push(candidate);
      }
      for (const [column, ctx] of columns.entries()) {
        sheet.fillStyle = '#f5ead0';
        sheet.fillRect(column * 300, row * 300, 300, 300);
        sheet.drawImage(ctx.canvas, column * 300 + 5, row * 300 + 5, cropWidth * scale, cropHeight * scale);
      }
      return { id, shift, crop: [left, top, cropWidth, cropHeight], exposed, exposedTouchingRetained,
        ...(trial ? { donorPixels, donorWouldFillOriginalOpenings,
          boundaryColorMean: donorPixels ? boundaryColorSum / donorPixels : null } : {}) };
    });
    document.body.style.margin = '0';
    document.body.append(sheet.canvas);
    return { browserChecks, movedChecks };
  }, { width, height, ids: drawOrder, checkUnderpaint, candidates: parts.map(({ id, polygon }, i) => ({
    id, polygon, shift: parts[i].shift ?? [[18, -18], [-20, 10], [26, -12]][i],
  })) }));
  await page.locator('canvas').screenshot({ path: fileURLToPath(new URL(
    checkUnderpaint ? 'underpaint-review.png' : 'moved-review.png', output,
  )) });
} finally {
  await browser.close();
}
if (browserChecks.some(check => check.changed)) throw Error(JSON.stringify(browserChecks));
const report = { masterSha256, width, height, rgbaChanged: 0, regions, browserChecks, movedChecks,
  ...(donorSources ? { donorSources } : {}) };
writeFileSync(new URL(checkUnderpaint ? 'underpaint-report.json' : 'report.json', output), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report));
