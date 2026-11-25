import { cpSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { fidelityHash as hash } from './stage-fidelity-candidate.mjs';
import { auditFidelityArt } from './audit-fidelity-art.mjs';

const build = resolve('build/qa/fidelity-execution-baseline');
const root = resolve('assets/source/magic_tree/fidelity_v1');
const baseline = resolve(build, 'static-art-candidate-registered');
const output = resolve(build, 'static-art-candidate-dual-bright-root');
const masterPath = resolve(root, 'raw/mature-master-v2.png');
const master = PNG.sync.read(readFileSync(masterPath));
const decode = path => PNG.sync.read(readFileSync(path));
const manifest = JSON.parse(readFileSync(resolve(root, 'manifest.json'), 'utf8'));
const details = [
  { id: 'mature-root-left-bright-detail-candidate-v1', target: [596, 1110, 624, 1138], offset: [0, 1] },
  { id: 'mature-root-right-bright-detail-candidate-v1', target: [731, 1030, 758, 1058], offset: [-3, -2] },
];
const density = 5400 / master.width;
const luma = (image, i) => .2126 * image.data[i] + .7152 * image.data[i + 1] + .0722 * image.data[i + 2];

auditFidelityArt(resolve(baseline, 'tree_art.json'), { masterPath });
const donors = details.map(detail => {
  const entry = manifest.sources.find(source => source.id === detail.id);
  const bytes = readFileSync(resolve(root, entry.path));
  if (hash(bytes) !== entry.sha256) throw Error('根纹候选源图哈希不符');
  return { ...detail, source: PNG.sync.read(bytes), reference: entry.referenceRect };
});
cpSync(baseline, output, { recursive: true, force: true });
const art = JSON.parse(readFileSync(resolve(output, 'tree_art.json'), 'utf8'));
const report = [];

for (const { id, rect: [tx, ty, tw, th] } of art.readingDetailWide) {
  const matches = donors.filter(({ target: [l, t, r, b] }) => tx < r && ty < b && tx + tw > l && ty + th > t);
  if (!matches.length) continue;
  const page = art.pages.find(p => p.id === id);
  const file = resolve(output, page.path);
  const tile = decode(file);
  let changes = 0;
  for (const { source, reference: [rx, ry, rw, rh], target: [l, t, r, b], offset: [dx, dy] } of matches) {
    const pixel = (x, y) => {
      const u = Math.floor((x - rx + dx) * source.width / rw);
      const v = Math.floor((y - ry + dy) * source.height / rh);
      return u >= 0 && u < source.width && v >= 0 && v < source.height ? (v * source.width + u) * 4 : -1;
    };
    for (let y = 0; y < tile.height; y++) for (let x = 0; x < tile.width; x++) {
      const u = tx + (x + .5) * tw / tile.width;
      const v = ty + (y + .5) * th / tile.height;
      const edge = Math.min(u - l, r - u, v - t, b - v) * density;
      if (edge <= 0) continue;
      const i = (y * tile.width + x) * 4;
      const at = pixel(u, v);
      const original = (Math.floor(v) * master.width + Math.floor(u)) * 4;
      if (!tile.data[i + 3] || master.data[original + 3] < 240 ||
          source.data[at + 3] < 240 || at < 0 || luma(master, original) < 115) continue;
      let count = 0;
      let sum = 0;
      for (let j = -5; j <= 5; j++) for (let k = -5; k <= 5; k++) {
        if (j * j + k * k > 25) continue;
        const neighbor = pixel(u + k / density, v + j / density);
        if (neighbor < 0 || source.data[neighbor + 3] < 240) continue;
        sum += luma(source, neighbor);
        count++;
      }
      if (!count) continue;
      const f = Math.min(1, edge / 12);
      // 宽屏页按约一半透明度合成，0.70 残差在画面中约为 0.35。
      const delta = Math.round(Math.max(-13, Math.min(13, luma(source, at) - sum / count)) * f * f * (3 - 2 * f) * .70);
      if (!delta) continue;
      for (let c = 0; c < 3; c++) tile.data[i + c] = Math.max(0, Math.min(255, tile.data[i + c] + delta));
      changes++;
    }
  }
  if (!changes) continue;
  const bytes = PNG.sync.write(tile);
  writeFileSync(file, bytes);
  page.sha256 = hash(bytes);
  report.push({ id, changes, sha256: page.sha256 });
}
if (!report.length) throw Error('已登记根纹范围未触及宽屏细节页');
writeFileSync(resolve(output, 'tree_art.json'), JSON.stringify(art, null, 2) + '\n');
auditFidelityArt(resolve(output, 'tree_art.json'), { masterPath });
console.log(JSON.stringify(report));
