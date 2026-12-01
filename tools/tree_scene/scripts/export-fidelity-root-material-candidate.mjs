import { cpSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { auditFidelityArt } from './audit-fidelity-art.mjs';
import { fidelityHash as hash } from './stage-fidelity-candidate.mjs';

const build = resolve('build/qa/fidelity-execution-baseline');
const root = resolve('assets/source/magic_tree/fidelity_v1');
const source = resolve(build, 'static-art-candidate-dual-bright-root');
const rootGrooves = process.argv.includes('--root-grooves');
const output = resolve(build, 'static-art-candidate-master-material-hole-linear'
  + (rootGrooves ? '-grooves' : ''));
const masterPath = resolve(root, 'raw/mature-master-v2.png');
const master = PNG.sync.read(readFileSync(masterPath));
const manifest = JSON.parse(readFileSync(resolve(root, 'manifest.json'), 'utf8'));
const entry = manifest.sources.find(s => s.id === 'mature-master-reference-material-candidate-v3');
const bytes = readFileSync(resolve(root, entry.path));
if (hash(bytes) !== entry.sha256) throw Error('重制候选源图哈希不符');
const donor = PNG.sync.read(bytes);
if (donor.width !== master.width || donor.height !== master.height) throw Error('源稿尺寸不匹配');

auditFidelityArt(resolve(source, 'tree_art.json'), { masterPath });
cpSync(source, output, { recursive: true, force: true });
const art = JSON.parse(readFileSync(resolve(output, 'tree_art.json'), 'utf8'));
const plaquePatches = new Set(art.plaques.flatMap(p => [p.framePatchId, p.paperPatchId, p.supportPatchId]));
const base = new Map(art.patches.filter(p => !plaquePatches.has(p.id)).map(p => {
  const [left, top, right, , , bottom] = p.restXY;
  return [p.pageId, [left, top, right - left, bottom - top]];
}));
const tiles = new Map([...(art.readingDetail ?? []), ...(art.readingDetailWide ?? [])].map(t => [t.id, t.rect]));
const channels = new Int16Array(master.width * master.height * 3);

function smooth(value) {
  const t = Math.max(0, Math.min(1, value));
  return t * t * (3 - 2 * t);
}

const offsets = [];
const grooves = [[490, 1092, 68, 37], [561, 1050, 37, 65], [698, 1063, 63, 53]];
for (let dy = -3; dy <= 3; dy++) for (let dx = -3; dx <= 3; dx++) {
  const distance = Math.hypot(dx, dy);
  if (distance <= 3) offsets.push({ shift: (dy * master.width + dx) * 4, distance });
}
// 只在共同实体中移植色差，靠近原孔与新稿边缘时平滑收回。
for (let y = 3; y < master.height - 3; y++) for (let x = 3; x < master.width - 3; x++) {
  const i = (y * master.width + x) * 4;
  if (Math.min(master.data[i + 3], donor.data[i + 3]) < 224) continue;
  let gap = 4;
  for (const { shift, distance } of offsets) {
    const neighbor = i + shift + 3;
    if (Math.min(master.data[neighbor], donor.data[neighbor]) < 224) gap = Math.min(gap, distance);
  }
  const mix = smooth((gap - .5) / 3) * smooth((y - 890) / 75) * .92;
  for (let c = 0; c < 3; c++) {
    channels[(i / 4) * 3 + c] = Math.round((donor.data[i + c] - master.data[i + c]) * mix);
  }
  if (rootGrooves) {
    const local = Math.max(...grooves.map(([cx, cy, rx, ry]) =>
      smooth(1 - ((x - cx) / rx) ** 2 - ((y - cy) / ry) ** 2)));
    if (!local) continue;
    const luma = [.2126, .7152, .0722].reduce((sum, weight, c) =>
      sum + weight * (master.data[i + c] + channels[(i / 4) * 3 + c]), 0);
    // 加深根沟中间调，深黑、原根孔与亮脊保持。
    const tone = smooth((luma - 24) / 20) * (1 - smooth((luma - 64) / 46));
    const darkening = Math.round(18 * local * tone * smooth((gap - .5) / 3));
    for (let c = 0; c < 3; c++) channels[(i / 4) * 3 + c] -= darkening;
  }
}

const report = [];
for (const page of art.pages) {
  const rectangle = tiles.get(page.id) ?? base.get(page.id);
  if (!rectangle) continue;
  const [left, top, width, height] = rectangle;
  const path = resolve(output, page.path);
  const image = PNG.sync.read(readFileSync(path));
  let changes = 0;
  for (let y = 0; y < image.height; y++) for (let x = 0; x < image.width; x++) {
    const i = (y * image.width + x) * 4;
    if (!image.data[i + 3]) continue;
    // 所有页使用母稿像素中心，高清分页边界不重新定位取样。
    const sampleX = Math.max(0, Math.min(master.width - 1, left + (x + .5) * width / image.width - .5));
    const sampleY = Math.max(0, Math.min(master.height - 1, top + (y + .5) * height / image.height - .5));
    const x0 = Math.floor(sampleX), y0 = Math.floor(sampleY);
    const horizontal = sampleX - x0, vertical = sampleY - y0;
    const x1 = Math.min(x0 + 1, master.width - 1), y1 = Math.min(y0 + 1, master.height - 1);
    const topLeft = (y0 * master.width + x0) * 3, topRight = (y0 * master.width + x1) * 3;
    const bottomLeft = (y1 * master.width + x0) * 3, bottomRight = (y1 * master.width + x1) * 3;
    let modified = false;
    for (let channel = 0; channel < 3; channel++) {
      const upper = channels[topLeft + channel] * (1 - horizontal) + channels[topRight + channel] * horizontal;
      const lower = channels[bottomLeft + channel] * (1 - horizontal) + channels[bottomRight + channel] * horizontal;
      const delta = Math.round(upper * (1 - vertical) + lower * vertical);
      if (!delta) continue;
      image.data[i + channel] = Math.min(255, Math.max(0, image.data[i + channel] + delta));
      modified = true;
    }
    if (modified) changes++;
  }
  if (!changes) continue;
  const pageBytes = PNG.sync.write(image);
  page.sha256 = hash(pageBytes);
  writeFileSync(path, pageBytes);
  report.push({ id: page.id, changes, sha256: page.sha256 });
}
if (!report.length) throw Error('根部候选未生成纹理差异');
writeFileSync(resolve(output, 'tree_art.json'), JSON.stringify(art, null, 2) + '\n');
auditFidelityArt(resolve(output, 'tree_art.json'), { masterPath });
console.log(JSON.stringify(report));
