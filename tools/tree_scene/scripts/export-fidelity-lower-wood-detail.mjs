import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { readingTrunkDetail } from './export-fidelity-reference-layers.mjs';

const [input, output, ...extra] = process.argv.slice(2);
if (!input || !output || extra.length || resolve(input) === resolve(output)) {
  throw Error('用法：node export-fidelity-lower-wood-detail.mjs <原复验工程> <新覆盖文件目录>');
}
const digest = bytes => createHash('sha256').update(bytes).digest('hex');
const sources = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const registry = JSON.parse(readFileSync(new URL('manifest.json', sources)));
const specs = [
  {
    folder: 'tree_fidelity_middle',
    master: 'middle-reference-bridge-v1',
    donor: 'middle-current-root-plate-v1',
    tile: 'middle-current-root-plate-detail',
    rect: [385, 1178, 270, 170],
    minimum: [1341, 844],
    baseline: '8b49d1b96a3813d17eae3a373c850545afb8b59b99a059a252a79dd089811c19',
    expected: '06ddd4596a1a96f63c450b0ef7c12b0e62dd192c7f7b5a476c58d84d890f244b',
  },
  {
    folder: 'tree_fidelity_candidate',
    master: 'mature-reference-cutout-v1',
    donor: 'mature-lower-trunk-detail-v1',
    tile: 'mature-lower-trunk-detail',
    rect: [416, 818, 246, 223],
    minimum: [1222, 1108],
    baseline: 'cd14d21c4a691bd7b37e909a9dc48b9ad8c980f171f6b32958115b68326d4327',
    expected: '159c81d7e3d8ebfc2bd0f21b13e06367176ffce04e4e9a2f2d791b159210312d',
    protectGlow: true,
  },
];

function readSource(id) {
  const record = registry.sources.find(entry => entry.id === id);
  const bytes = readFileSync(new URL(record.path, sources));
  if (digest(bytes) !== record.sha256) throw Error('源稿哈希不符：' + id);
  return PNG.sync.read(bytes);
}

function glowMask(master, [left, top, width, height]) {
  const mask = new Uint8Array(width * height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const offset = ((y + top) * master.width + x + left) * 4;
      const [red, green, blue] = master.data.subarray(offset, offset + 3);
      if (red < 180 || green < 105 || red - blue < 85 || green - blue < 40) continue;
      // 在金色脉络周围留三源像素，阻止高清残差进入亮边。
      for (let row = Math.max(0, y - 3); row <= Math.min(height - 1, y + 3); row++) {
        mask.fill(1, row * width + Math.max(0, x - 3), row * width + Math.min(width, x + 4));
      }
    }
  }
  return mask;
}

const exports = specs.map(spec => {
  const baseline = readFileSync(resolve(input, spec.folder, 'tree_art.json'));
  if (digest(baseline) !== spec.baseline) throw Error('复验输入清单不符：' + spec.folder);
  const manifest = JSON.parse(baseline);
  const master = readSource(spec.master);
  const donor = readSource(spec.donor);
  const mask = spec.protectGlow ? glowMask(master, spec.rect) : null;
  const [, , cropWidth, cropHeight] = spec.rect;
  let bytes;
  const tile = readingTrunkDetail(master, donor, spec.rect, spec.minimum, (_, detail) => {
    const png = PNG.sync.read(detail);
    for (let y = 0; y < png.height; y++) {
      for (let x = 0; x < png.width; x++) {
        const sourceX = Math.floor((x + 0.5) * cropWidth / png.width);
        const sourceY = Math.floor((y + 0.5) * cropHeight / png.height);
        const offset = (y * png.width + x) * 4 + 3;
        png.data[offset] = mask?.[sourceY * cropWidth + sourceX] ? 0 : Math.round(png.data[offset] / 2);
      }
    }
    bytes = PNG.sync.write(png);
    if (digest(bytes) !== spec.expected) throw Error('输出页与实拍哈希不符：' + spec.tile);
    manifest.pages.push({
      id: spec.tile, path: spec.tile + '.png', width: png.width, height: png.height, sha256: spec.expected,
    });
  }, spec.tile);
  manifest.readingDetail.push(tile);
  return { spec, bytes, manifest };
});

for (const { spec, bytes, manifest } of exports) {
  const directory = resolve(output, spec.folder);
  mkdirSync(directory, { recursive: true });
  writeFileSync(resolve(directory, spec.tile + '.png'), bytes, { flag: 'wx' });
  writeFileSync(resolve(directory, 'tree_art.json'), JSON.stringify(manifest, null, 2) + '\n', { flag: 'wx' });
}
