import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';

import { readingTrunkDetail } from './export-fidelity-reference-layers.mjs';

const [input, output, option, ...extra] = process.argv.slice(2);
const lowerTrunkDetail = option === '--lower-trunk-detail';
if (!input || !output || resolve(input) === resolve(output) || (option && !lowerTrunkDetail) || extra.length) {
  throw Error('用法：node export-fidelity-middle-v3.mjs <原中龄目录> <新导出目录> [--lower-trunk-detail]');
}
const digest = bytes => createHash('sha256').update(bytes).digest('hex');
const readBase = name => readFileSync(resolve(input, name));
const baseline = readBase('tree_art.json');
if (digest(baseline) !== '9a840be0b78f3d01fc398a391c05791a69eaffb61dd927a39a56dff155bef06a') {
  throw Error('本候选仅适配已联审的中龄四层清单');
}
const manifest = JSON.parse(baseline);
function readPage(id) {
  const record = manifest.pages.find(page => page.id === id);
  const bytes = readBase(record.path);
  if (digest(bytes) !== record.sha256) throw Error('基础纹理哈希不符：' + id);
  return PNG.sync.read(bytes);
}
const source = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const registry = JSON.parse(readFileSync(new URL('manifest.json', source)));
function readSource(id) {
  const record = registry.sources.find(item => item.id === id);
  const bytes = readFileSync(new URL(record.path, source));
  if (digest(bytes) !== record.sha256) throw Error('源稿哈希不符：' + id);
  return PNG.sync.read(bytes);
}
const donor = readSource('middle-left-plaque-bridge-oblique-v3');

const lower = readPage('left');
const support = new PNG({ width: lower.width, height: lower.height });
// 在纸窗外裁短旧承托，同一供体沿轴转入母枝。
for (let y = 950; y < 1100; y++) for (let x = 900; x < lower.width; x++) {
  const at = (y * lower.width + x) * 4;
  const widthFade = Math.max(0, Math.min(1, (x - 907) / 26));
  const edgeFade = Math.max(0, Math.min(1, (y - 950) / 18, (1100 - y) / 18));
  const weight = widthFade * edgeFade;
  if (weight === 0) continue;
  const t = (x - 900) / 230;
  const sx = Math.round(305 + t * 690);
  const sy = Math.round(553 - 38 * t * t + (y - 1050) * 4.05);
  if (sy >= 0 && sy < donor.height) {
    const offset = (sy * donor.width + sx) * 4;
    donor.data.copy(support.data, at, offset, offset + 4);
    const taper = Math.min(1, Math.max(0, (1060 - x) / 30));
    const rim = Math.min(1, Math.max(0, (y - (1001 - 10 * t)) / 13));
    support.data[at + 3] = Math.round(donor.data[offset + 3] * weight * taper * rim);
  }
  lower.data[at + 3] = Math.round(lower.data[at + 3] * (1 - weight));
}

// 求不透明木纹的局部低频颜色，不把裁片透明边缘算进均值。
function opaqueMean(image) {
  const stride = image.width + 1;
  const sums = Array.from({ length: 4 }, () => new Float64Array(stride * (image.height + 1)));
  for (let y = 1; y <= image.height; y++) for (let x = 1; x <= image.width; x++) {
    const at = ((y - 1) * image.width + x - 1) * 4;
    const i = y * stride + x;
    for (let c = 0; c < 4; c++) {
      const value = image.data[at + 3] >= 240 ? (c === 3 ? 1 : image.data[at + c]) : 0;
      const channel = sums[c];
      channel[i] = value + channel[i - 1] + channel[i - stride] - channel[i - stride - 1];
    }
  }
  return (x, y, radius) => {
    const x0 = Math.max(0, Math.floor(x - radius));
    const x1 = Math.min(image.width, Math.ceil(x + radius + 1));
    const y0 = Math.max(0, Math.floor(y - radius));
    const y1 = Math.min(image.height, Math.ceil(y + radius + 1));
    const area = sums.map(channel => channel[y1 * stride + x1] - channel[y0 * stride + x1]
      - channel[y1 * stride + x0] + channel[y0 * stride + x0]);
    return area[3] ? area.slice(0, 3).map(value => value / area[3]) : null;
  };
}
const shared = readPage('shared-wood-and-foliage');
const [ox, oy] = manifest.sourceLayers.offsets['shared-wood-and-foliage'];
const rect = [416, 769, 54, 60];
const scale = 12;
const tile = new PNG({ width: rect[2] * scale, height: rect[3] * scale });
const donorMean = opaqueMean(donor);
const woodMean = opaqueMean(shared);
let covered = 0;
for (let y = 0; y < tile.height; y++) for (let x = 0; x < tile.width; x++) {
  const mx = rect[0] + (x + .5) / scale;
  const my = rect[1] + (y + .5) / scale;
  const sx = Math.floor(1000 + (mx - 443) * scale);
  const sy = Math.floor(525 + (my - 799) * scale);
  const base = ((Math.floor(my) - oy) * shared.width + Math.floor(mx) - ox) * 4;
  if (shared.data[base + 3] < 245) continue;
  let distance = 4;
  for (let dy = -4; dy <= 4; dy++) for (let dx = -4; dx <= 4; dx++) {
    if (shared.data[base + (dy * shared.width + dx) * 4 + 3] >= 245) continue;
    distance = Math.min(distance, Math.hypot(Math.floor(mx) + dx + .5 - mx, Math.floor(my) + dy + .5 - my));
  }
  const edge = Math.max(0, Math.min(1, (distance - 1.1) / 2.9));
  const fade = edge * edge * (3 - 2 * edge);
  const origin = (sy * donor.width + sx) * 4;
  const at = (y * tile.width + x) * 4;
  const shape = Math.max(0, 1 - ((mx - 443) / 27) ** 2 - ((my - 799) / 30) ** 2);
  donor.data.copy(tile.data, at, origin, origin + 4);
  tile.data[at + 3] = Math.round(tile.data[at + 3] * Math.min(.88, shape * 1.44) * fade);
  if (!tile.data[at + 3]) continue;
  covered++;
  const woodColor = woodMean(mx - ox, my - oy, 3);
  const donorColor = donorMean(sx, sy, 36);
  if (!woodColor || !donorColor) continue;
  for (let c = 0; c < 3; c++) {
    const delta = .68 * (woodColor[c] - donorColor[c]);
    tile.data[at + c] = Math.round(Math.max(0, Math.min(255, tile.data[at + c] + delta)));
  }
}

const chapter = manifest.plaques.find(plaque => plaque.id === 'chapter-b');
const frame = manifest.patches.find(patch => patch.id === chapter.framePatchId);
const paper = manifest.patches.find(patch => patch.id === chapter.paperPatchId);
const root = [443, 799], tip = [332.6, 747.4];
const axisLengthSquared = Math.hypot(102, 12) ** 2;
const dx = root[0] - tip[0], dy = root[1] - tip[1];
const real = (dx * 102 + dy * (-12)) / axisLengthSquared;
const imaginary = (dy * 102 - dx * (-12)) / axisLengthSquared;
const uv = [[900, 985], [lower.width, 985], [lower.width, 1100], [900, 1100]];
const restXY = uv.flatMap(([x, y]) => [
  tip[0] + (x - 920) * real - (y - 1052) * imaginary,
  tip[1] + (x - 920) * imaginary + (y - 1052) * real,
]);
const files = new Map();
for (const [id, png] of [['lower-left', lower], ['join-support', support], ['join-native-detail', tile]]) {
  const bytes = PNG.sync.write(png), path = id + '.png';
  manifest.pages.push({ id, path, width: png.width, height: png.height, sha256: digest(bytes) });
  files.set(path, bytes);
}
manifest.readingDetail.push({ id: 'join-native-detail', rect, covered });
for (const patch of manifest.patches) {
  if (patch.order >= paper.order) patch.order++;
}
manifest.patches.push({
  ...frame, id: 'join-support', pageId: 'join-support', order: paper.order - 1,
  restXY, uvXY: uv.flat(), indices: [0, 1, 2, 0, 2, 3],
  supportAxis: [...root, ...tip], supportFramePoint: tip, outsidePaperPatchId: paper.id,
});
chapter.readingSupportPatchId = 'join-support';
chapter.readingFramePageId = 'lower-left';
const baselineSha = digest(JSON.stringify(manifest));
if (baselineSha !== '914e58aa8f37ab9657bcbf99dffeab7ddd8bdccf6f329f6c198bec85cacdfcec') {
  throw Error('导出结果与 27 镜已联审版本不一致：' + baselineSha);
}
if (lowerTrunkDetail) {
  const detail = readingTrunkDetail(
    readSource('middle-reference-bridge-v1'), readSource('middle-lower-trunk-detail-source-v1'),
    [395, 804, 184, 251], [914, 1246], (id, data) => {
      const sha256 = digest(data);
      if (sha256 !== '68b2ca434a502872df5a63a421f0d73df165c87c81e4f6477dfc7e8572c9e4f9') {
        throw Error('下方主干纹理与已复拍试件不一致：' + sha256);
      }
      const { width, height } = PNG.sync.read(data);
      const path = id + '.png';
      manifest.pages.push({ id, path, width, height, sha256 });
      files.set(path, data);
    }, 'middle-lower-trunk-detail',
  );
  // 重叠区域由分叉页保留原有木纹。
  const joinIndex = manifest.readingDetail.findIndex(item => item.id === 'join-native-detail');
  manifest.readingDetail.splice(joinIndex, 0, detail);
}
const bytes = Buffer.from(JSON.stringify(manifest));
mkdirSync(output, { recursive: true });
files.set('tree_art.json', bytes);
for (const [name, data] of files) writeFileSync(resolve(output, name), data, { flag: 'wx' });
console.log(digest(bytes), [...files.keys()]);
