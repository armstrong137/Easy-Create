import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { fidelityHash } from './stage-fidelity-candidate.mjs';

const root = resolve('assets/source/magic_tree/fidelity_v1');
const withRoot = process.argv.includes('--root-collar');
const output = resolve('build/qa/fidelity-execution-baseline',
  withRoot ? 'middle-rear-canopy-root-detail' : 'middle-rear-canopy-detail');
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

const rootDonor = withRoot ? readSource('raw/middle-root-collar-detail-source-v1.png') : null;
if (rootDonor) {
  const [left, top, dw, dh] = readRect([420, 980, 288, 240], composite.image);
  const native = rootDonor.image;
  const {width, height} = native;
  const page = new PNG({width, height});
  let covered = 0;
  for (let y = 3; y < height - 3; y++) for (let x = 3; x < width - 3; x++) {
    const sx = left + (x + .5) * dw / width - .5;
    const sy = top + (y + .5) * dh / height - .5;
    const bx = Math.floor(sx), by = Math.floor(sy);
    const fx = sx - bx, fy = sy - by;
    const colors = [0, 0, 0];
    let safe = true;
    for (let j = 0; j <= 1; j++) for (let i = 0; i <= 1; i++) {
      const source = offset(composite.image, bx + i, by + j);
      safe &&= baked[source + 3] >= 248;
      const weight = (i ? fx : 1-fx) * (j ? fy : 1-fy);
      for (let c = 0; c < 3; c++) colors[c] += baked[source + c] * weight;
    }
    const d = offset(native, x, y);
    if (!safe || native.data[d + 3] < 240) continue;
    const mean = [0, 0, 0];
    let samples = 0;
    for (let j = -3; j <= 3; j++) for (let i = -3; i <= 3; i++) {
      const n = offset(native, x + i, y + j);
      if (native.data[n + 3] < 240) continue;
      for (let c = 0; c < 3; c++) mean[c] += native.data[n + c];
      samples++;
    }
    if (samples !== 49) continue;
    const mismatch = colors.reduce((sum, value, c) => sum + Math.abs(value - mean[c] / samples), 0) / 3;
    const edge = Math.min(x, y, width - 1 - x, height - 1 - y);
    const strength = Math.min(1, edge / 80) * Math.max(0, 1 - mismatch / 32);
    if (!strength) continue;
    for (let c = 0; c < 3; c++) {
      const grain = Math.max(-10, Math.min(10, (native.data[d + c] - mean[c] / samples) * .65));
      page.data[d+c] = Math.max(0, Math.min(255, Math.round(colors[c] + grain)));
    }
    page.data[d+3] = Math.round(strength * 255);
    covered += page.data[d+3] > 0;
  }
  if (!covered) throw Error('根颈高清页无可用实体纹理');
  const bytes = PNG.sync.write(page);
  pages.push({id: 'root-collar', path: 'root-collar.png', rect: [left, top, dw, dh],
    width, height, covered, sha256: fidelityHash(bytes), bytes});
}

mkdirSync(output, { recursive: true });
for (const page of pages) writeFileSync(resolve(output, page.path), page.bytes);
const report = {
  source: [base, composite, donor, ...(rootDonor ? [rootDonor] : [])].map(({ path, sha256 }) => ({ path, sha256 })),
  blend: 'srcATop',
  pages: pages.map(({ bytes, ...record }) => record),
};
writeFileSync(resolve(output, 'detail.json'), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report.pages));
