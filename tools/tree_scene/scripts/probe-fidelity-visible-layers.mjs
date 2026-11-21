import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { PNG } from 'pngjs';
import { chromium } from 'playwright';
import { fileURLToPath } from 'node:url';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/visible-layers/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const bytes = readFileSync(new URL(layout.masterPath, root));
const sha256 = data => createHash('sha256').update(data).digest('hex');
if (sha256(bytes) !== layout.masterSha256) throw Error('母稿哈希不符');
const master = PNG.sync.read(bytes);
const { width, height } = master;
if (width !== layout.canvas[0] || height !== layout.canvas[1]) throw Error('母稿尺寸不符');

const [shared, ...parts] = layout.visibleSource.regions;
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
let browserChecks, movedChecks;
try {
  const page = await browser.newPage();
  const assets = new Map([['master', bytes], ...layers.map(layer => [
    layer.id, readFileSync(new URL(layer.id + '.png', output)),
  ])]);
  await page.route('https://layers.invalid/**', route => route.fulfill({
    contentType: 'image/png',
    headers: { 'access-control-allow-origin': '*' },
    body: assets.get(new URL(route.request().url()).pathname.slice(1)),
  }));
  ({ browserChecks, movedChecks } = await page.evaluate(async ({ width, height, ids, candidates }) => {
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
    const browserChecks = [1254, 430, 1290].map(size => {
      const pixels = image => {
        const ctx = surface(size, size);
        ctx.imageSmoothingQuality = 'high';
        ctx.drawImage(image, 0, 0, size, size);
        return new Uint32Array(ctx.getImageData(0, 0, size, size).data.buffer);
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
    const sheet = surface(900, candidates.length * 300);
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
      const marked = surface(cropWidth, cropHeight);
      marked.drawImage(source, -left, -top);
      const inside = new Path2D('M' + polygon.join('L') + 'Z');
      let exposed = 0, exposedTouchingRetained = 0;
      for (let y = 1; y < cropHeight - 1; y++) {
        for (let x = 1; x < cropWidth - 1; x++) {
          const pixel = y * cropWidth + x;
          if (before[4 * pixel + 3] < 128 || after[4 * pixel + 3] >= 8) continue;
          exposed++;
          const touchesRetained = [-cropWidth, cropWidth, -1, 1].some(delta => {
            const neighbor = pixel + delta;
            return before[4 * neighbor + 3] >= 128 &&
              !marked.isPointInPath(inside, left + neighbor % cropWidth + 0.5, top + Math.floor(neighbor / cropWidth) + 0.5);
          });
          if (touchesRetained) exposedTouchingRetained++;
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
      for (const [column, ctx] of [originalCrop, copy, marked].entries()) {
        sheet.fillStyle = '#f5ead0';
        sheet.fillRect(column * 300, row * 300, 300, 300);
        sheet.drawImage(ctx.canvas, column * 300 + 5, row * 300 + 5, cropWidth * scale, cropHeight * scale);
      }
      return { id, shift, crop: [left, top, cropWidth, cropHeight], exposed, exposedTouchingRetained };
    });
    document.body.style.margin = '0';
    document.body.append(sheet.canvas);
    return { browserChecks, movedChecks };
  }, { width, height, ids: drawOrder, candidates: parts.map(({ id, polygon }, i) => ({
    id, polygon, shift: [[18, -18], [-20, 10], [26, -12]][i],
  })) }));
  await page.locator('canvas').screenshot({ path: fileURLToPath(new URL('moved-review.png', output)) });
} finally {
  await browser.close();
}
if (browserChecks.some(check => check.changed)) throw Error(JSON.stringify(browserChecks));
const report = { masterSha256: layout.masterSha256, width, height, rgbaChanged: 0, regions, browserChecks, movedChecks };
writeFileSync(new URL('report.json', output), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report));
