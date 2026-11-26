import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { fidelityHash } from './stage-fidelity-candidate.mjs';

const root = resolve('assets/source/magic_tree/fidelity_v1');
const output = resolve('build/qa/fidelity-execution-baseline/middle-rear-canopy-detail');
const manifest = JSON.parse(readFileSync(resolve(root, 'manifest.json'), 'utf8'));
const layout = JSON.parse(readFileSync(resolve(root, 'art_layout.json'), 'utf8'));
const draft = layout.ageReferenceDraft.middleShoulderRearCanopyAreaSampleDraft;

function readSource(path) {
  const record = manifest.sources.find(source => source.path === path);
  if (!record) throw Error('找不到登记源稿：' + path);
  const bytes = readFileSync(resolve(root, path));
  if (fidelityHash(bytes) !== record.sha256) throw Error('源稿哈希不一致：' + path);
  const image = PNG.sync.read(bytes);
  if (image.width !== record.width || image.height !== record.height) {
    throw Error('源稿解码尺寸不一致：' + path);
  }
  return { path, sha256: record.sha256, image };
}

function readRect(rect, image) {
  const [x, y, width, height] = rect;
  if (rect.length !== 4 || !rect.every(Number.isInteger) ||
      x < 0 || y < 0 || width <= 0 || height <= 0 ||
      x + width > image.width || y + height > image.height) {
    throw Error('后冠裁区越界：' + JSON.stringify(rect));
  }
  return rect;
}

const base = readSource(draft.base);
const composite = readSource(draft.source);
const donor = readSource(draft.donor);

if (base.image.width !== composite.image.width ||
    base.image.height !== composite.image.height) {
  throw Error('中龄母图与后冠合成图尺寸不一致');
}
const original = base.image.data;
const baked = composite.image.data;
const full = donor.image.data;
const offset = (image, x, y) => (y * image.width + x) * 4;

const pages = draft.areas.map(({ id, src, dst }) => {
  const [sx, sy, width, height] = readRect(src, donor.image);
  const [dx, dy, dw, dh] = readRect(dst, base.image);
  const page = new PNG({ width, height });
  let covered = 0;
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const mx = dx + Math.floor((x + .5) * dw / width);
    const my = dy + Math.floor((y + .5) * dh / height);
    const i = offset(base.image, mx, my);
    const d = offset(donor.image, sx + x, sy + y);
    const out = offset(page, x, y);

    const gain = (baked[i + 3] - original[i + 3]) / 255;
    if (gain < .2 || baked[i + 3] < 224 || full[d + 3] < 240) continue;

    // 仅采集实体内部的细节，叶缘仍以基础合成图的透明度为准。
    const mean = [0, 0, 0];
    let count = 0;
    for (let v = Math.max(0, y - 2); v <= Math.min(height - 1, y + 2); v++) {
      for (let u = Math.max(0, x - 2); u <= Math.min(width - 1, x + 2); u++) {
        const neighbor = offset(donor.image, sx + u, sy + v);
        if (full[neighbor + 3] < 224) continue;
        for (let c = 0; c < 3; c++) mean[c] += full[neighbor + c];
        count++;
      }
    }
    if (count < 16) continue;
    for (let c = 0; c < 3; c++) {
      const delta = Math.max(-12, Math.min(12, Math.round((full[d + c] - mean[c] / count) * .65)));
      page.data[out + c] = Math.max(0, Math.min(255, baked[i + c] + delta));
    }
    page.data[out + 3] = Math.round(Math.min(1, (gain - .2) / .55) * 255);
    covered += page.data[out + 3] > 0;
  }
  if (!covered) throw Error('后冠细节页为空：' + id);
  const bytes = PNG.sync.write(page);
  return { id, path: id + '.png', rect: dst, width, height, covered, sha256: fidelityHash(bytes), bytes };
});

mkdirSync(output, { recursive: true });
for (const page of pages) writeFileSync(resolve(output, page.path), page.bytes);
const report = {
  source: [base, composite, donor].map(({ path, sha256 }) => ({ path, sha256 })),
  blend: 'srcATop',
  pages: pages.map(({ bytes, ...record }) => record),
};
writeFileSync(resolve(output, 'detail.json'), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report.pages));
