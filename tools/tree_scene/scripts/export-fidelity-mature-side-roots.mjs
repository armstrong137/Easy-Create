import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { readingTrunkDetail } from './export-fidelity-reference-layers.mjs';

const [input, output, ...extra] = process.argv.slice(2);
if (!input || !output || extra.length || resolve(input) === resolve(output)) {
  throw Error('用法：node export-fidelity-mature-side-roots.mjs <原成熟目录> <新输出目录>');
}
const digest = bytes => createHash('sha256').update(bytes).digest('hex');
const baseline = readFileSync(resolve(input, 'tree_art.json'));
if (digest(baseline) !== '592048f36bedd9846bf76eaf655e87d610fe88d15f3042b478ad552519db8ef0') {
  throw Error('成熟输入清单须为中龄主干复验包所用版本');
}
const manifest = JSON.parse(baseline);
const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const registry = JSON.parse(readFileSync(new URL('manifest.json', root)));

function readSource(id) {
  const record = registry.sources.find(entry => entry.id === id);
  const bytes = readFileSync(new URL(record.path, root));
  if (digest(bytes) !== record.sha256) throw Error('源稿哈希不符：' + id);
  return PNG.sync.read(bytes);
}

function registerLeftRoot(donor, sourceWidth, sourceHeight) {
  const { width, height } = donor;
  const result = new PNG({ width, height });
  // 使用已复拍的亮度相关性拟合，在预乘透明度空间重采样。
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const sx = x + (0.15180586907449212 + 0.009593679458239277 *
        ((x + 0.5) * sourceWidth / width)) * width / sourceWidth;
      const sy = y + (0.21251248904023035 + 0.022154028097791732 *
        ((y + 0.5) * sourceHeight / height)) * height / sourceHeight;
      const bx = Math.floor(sx);
      const by = Math.floor(sy);
      const dx = sx - bx;
      const dy = sy - by;
      let alpha = 0;
      const rgb = [0, 0, 0];
      for (let j = 0; j < 2; j++) {
        for (let k = 0; k < 2; k++) {
          const u = bx + k;
          const v = by + j;
          if (u < 0 || v < 0 || u >= width || v >= height) continue;
          const offset = (v * width + u) * 4;
          const weight = (k ? dx : 1 - dx) * (j ? dy : 1 - dy) * donor.data[offset + 3];
          alpha += weight;
          for (let channel = 0; channel < 3; channel++) rgb[channel] += weight * donor.data[offset + channel];
        }
      }
      const offset = (y * width + x) * 4;
      result.data[offset + 3] = Math.round(alpha);
      if (alpha) {
        for (let channel = 0; channel < 3; channel++) result.data[offset + channel] = Math.round(rgb[channel] / alpha);
      }
    }
  }
  return result;
}

const master = readSource('mature-reference-cutout-v1');
const files = new Map();
for (const [side, x, expected] of [
  ['left', 200, 'd228833ce87128891c06f78e5d6c283102a7fc81cb09cc6a073190c34ab36454'],
  ['right', 645, '0de254519b03b27c7a8e72c91dc0307ea377573435e556017ddde5010af415db'],
]) {
  const id = 'mature-' + side + '-root-current-detail';
  const donor = readSource('mature-current-' + side + '-root-detail-source-v1');
  const aligned = side === 'left' ? registerLeftRoot(donor, 228, 241) : donor;
  const tile = readingTrunkDetail(master, aligned, [x, 1090, 228, 241], [1132, 1197], (_, data) => {
    const png = PNG.sync.read(data);
    for (let i = 3; i < png.data.length; i += 4) png.data[i] = Math.round(png.data[i] / 2);
    const bytes = PNG.sync.write(png);
    if (digest(bytes) !== expected) throw Error('侧根输出与复拍页不一致：' + id);
    const path = id + '.png';
    manifest.pages.push({ id, path, width: png.width, height: png.height, sha256: expected });
    files.set(path, bytes);
  }, id);
  manifest.readingDetail.push(tile);
}
const encoded = JSON.stringify(manifest, null, 2) + '\n';
if (digest(encoded) !== 'cd14d21c4a691bd7b37e909a9dc48b9ad8c980f171f6b32958115b68326d4327') {
  throw Error('输出清单与移动复验包不一致');
}
files.set('tree_art.json', encoded);
mkdirSync(output, { recursive: true });
for (const [name, bytes] of files) writeFileSync(resolve(output, name), bytes, { flag: 'wx' });
