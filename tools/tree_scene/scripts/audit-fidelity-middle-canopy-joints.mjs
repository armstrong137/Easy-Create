import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { chromium } from 'playwright';
import { PNG } from 'pngjs';
import { splitReferenceLayers } from './export-fidelity-reference-layers.mjs';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const read = name => readFileSync(new URL(name, root));
const { sources } = JSON.parse(read('manifest.json'));
const layout = JSON.parse(read('art_layout.json'));
const visible = layout.middleReferenceVisibleLayers;
const draft = layout.middleReferenceHiddenExtensionsDraft;
const output = resolve(process.argv[2] ?? 'build/qa/fidelity-execution-baseline/middle-canopy-joint-audit');
const uri = bytes => 'data:image/png;base64,' + bytes.toString('base64');

function readSource(id) {
  const entry = sources.find(candidate => candidate.id === id);
  if (!entry) throw Error('未登记的源图：' + id);
  const bytes = read(entry.path);
  if (createHash('sha256').update(bytes).digest('hex') !== entry.sha256) throw Error('源图哈希不符：' + id);
  return bytes;
}

function inside(polygon, x, y) {
  let hit = false;
  for (let i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    const [a, b] = polygon[i], [u, v] = polygon[j];
    if ((b > y) !== (v > y) && x < (u - a) * (y - b) / (v - b) + a) hit = !hit;
  }
  return hit;
}

const master = PNG.sync.read(readSource(draft.sourceId));
const { width, height } = master;
const pages = new Map();
const layers = splitReferenceLayers(master, [], visible, (id, bytes) => pages.set(id, bytes));
const settings = {
  'rear-crown': { crop: [380, 100, 290, 278], fixedRadius: 55, fullRadius: 145 },
  'right-front-crown': { crop: [730, 489, 250, 175], fixedRadius: 130, fullRadius: 190 },
};
const regions = draft.regions.map(region => {
  const png = PNG.sync.read(pages.get(region.id));
  const [ox, oy] = layers.offsets[region.id];
  const active = new PNG({ width, height });
  const fixed = new PNG({ width, height });
  for (let y = 0; y < png.height; y++) {
    for (let x = 0; x < png.width; x++) {
      const from = (y * png.width + x) * 4;
      const to = ((y + oy) * width + x + ox) * 4;
      const portion = inside(region.activityOutline, x + ox + 0.5, y + oy + 0.5) ? active : fixed;
      png.data.copy(portion.data, to, from, from + 4);
    }
  }
  const [donor] = region.donors;
  return {
    id: region.id, pivot: region.pivot, active: uri(PNG.sync.write(active)), fixed: uri(PNG.sync.write(fixed)),
    donor: uri(readSource(donor.sourceId)), rect: donor.referenceRect, offset: donor.offset,
    warp: settings[region.id],
  };
});

const browser = await chromium.launch({ channel: 'chrome' });
try {
  const tab = await browser.newPage();
  const rows = await tab.evaluate(async ({ width, height, layers, regions, supplemental }) => {
    function context(w = width, h = height, readFrequently = true) {
      return Object.assign(document.createElement('canvas'), { width: w, height: h })
        .getContext('2d', { willReadFrequently: readFrequently });
    }
    async function decode(src) {
      const image = new Image();
      image.src = src;
      await image.decode();
      return image;
    }
    function rgba(ctx) {
      return ctx.getImageData(0, 0, width, height).data;
    }

    const pages = await Promise.all(layers.map(async layer => ({ ...layer, image: await decode(layer.src) })));
    const reference = context();
    for (const layer of pages) reference.drawImage(layer.image, ...layer.origin);
    const rest = rgba(reference);
    const inputs = await Promise.all(regions.map(async region => {
      const donorContext = context(width, height, false);
      const [x, y, w, h] = region.rect;
      const [dx, dy] = region.offset;
      donorContext.drawImage(await decode(region.donor), x + dx, y + dy, w, h);
      const active = await decode(region.active);
      const activeContext = context();
      activeContext.drawImage(active, 0, 0);
      return { ...region, active, fixed: await decode(region.fixed), donor: rgba(donorContext),
        pixels: rgba(activeContext), frames: new Map() };
    }));
    const rear = inputs.find(input => input.id === 'rear-crown');
    const extra = context(width, height, false);
    extra.drawImage(await decode(supplemental), ...rear.rect);
    const extraData = rgba(extra);

    function warp(input, angle) {
      if (input.frames.has(angle)) return input.frames.get(angle);
      const [left, top, w, h] = input.warp.crop;
      const { fixedRadius, fullRadius } = input.warp;
      const [px, py] = input.pivot;
      const ctx = context(w, h, false), out = ctx.createImageData(w, h);
      // 转角只随半径变化，同半径可直接用负角反解。
      for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
          const u = x + left + 0.5 - px, v = y + top + 0.5 - py;
          const radius = Math.hypot(u, v);
          const t = Math.max(0, Math.min(1, (radius - fixedRadius) / (fullRadius - fixedRadius)));
          const theta = -angle * t * t * (3 - 2 * t) * Math.PI / 180;
          const cos = Math.cos(theta), sin = Math.sin(theta);
          const sx = px + u * cos - v * sin - 0.5, sy = py + u * sin + v * cos - 0.5;
          const ix = Math.floor(sx), iy = Math.floor(sy), fx = sx - ix, fy = sy - iy;
          let alpha = 0;
          const colors = [0, 0, 0];
          for (let dy = 0; dy < 2; dy++) {
            for (let dx = 0; dx < 2; dx++) {
              const at = ((iy + dy) * width + ix + dx) * 4;
              const weight = input.pixels[at + 3] * (dx ? fx : 1 - fx) * (dy ? fy : 1 - fy);
              alpha += weight;
              for (let c = 0; c < 3; c++) colors[c] += weight * input.pixels[at + c];
            }
          }
          const target = (y * w + x) * 4;
          out.data[target + 3] = Math.round(alpha);
          if (alpha) for (let c = 0; c < 3; c++) out.data[target + c] = Math.round(colors[c] / alpha);
        }
      }
      ctx.putImageData(out, 0, 0);
      input.frames.set(angle, ctx.canvas);
      return ctx.canvas;
    }

    function render(angles) {
      const ctx = context();
      for (const layer of pages) {
        const index = inputs.findIndex(input => input.id === layer.id);
        if (index < 0) {
          ctx.drawImage(layer.image, ...layer.origin);
          continue;
        }
        const input = inputs[index], angle = angles[index];
        const [x, y] = input.pivot;
        ctx.drawImage(input.fixed, 0, 0);
        if (input.warp && angle !== 0) {
          ctx.drawImage(warp(input, angle), ...input.warp.crop.slice(0, 2));
          continue;
        }
        ctx.save();
        ctx.translate(x, y);
        ctx.rotate(angle * Math.PI / 180);
        ctx.translate(-x, -y);
        ctx.drawImage(input.active, 0, 0);
        ctx.restore();
      }
      return ctx;
    }

    const result = [];
    const values = [-8, -4, 0, 4, 8];
    for (const angles of values.flatMap(a => values.flatMap(b => values.map(c => [a, b, c])))) {
      const before = render(angles), moved = rgba(before);
      const combined = context(), under = combined.createImageData(width, height);
      for (let at = 3; at < rest.length; at += 4) {
        const deficit = rest[at] - moved[at];
        if (rest[at] < 8 || deficit <= 0) continue;
        const selected = inputs.reduce((best, input) => input.donor[at] > best[at] ? input.donor : best, inputs[0].donor);
        for (let c = 1; c <= 3; c++) under.data[at - c] = selected[at - c];
        under.data[at] = Math.round(selected[at] * deficit / (255 - moved[at]));
      }
      combined.putImageData(under, 0, 0);
      combined.drawImage(before.canvas, 0, 0);
      const first = rgba(combined);
      const [left, top, w, h] = rear.rect;
      for (let y = top; y < top + h; y++) {
        for (let x = left; x < left + w; x++) {
          const at = (y * width + x) * 4 + 3;
          if (rest[at] < 248 || first[at] >= 128 || extraData[at] < 128) continue;
          for (let c = 1; c <= 3; c++) under.data[at - c] = extraData[at - c];
          under.data[at] = Math.round(extraData[at] * (rest[at] - moved[at]) / (255 - moved[at]));
        }
      }
      combined.putImageData(under, 0, 0);
      combined.drawImage(before.canvas, 0, 0);
      const patched = rgba(combined);
      let rawLoss = 0, remaining = 0, internal = 0, filled = 0, restDiff = 0;
      const zero = angles.every(angle => angle === 0);
      for (let i = 0; i < width * height; i++) {
        const at = i * 4 + 3;
        rawLoss += rest[at] >= 248 && moved[at] < 128;
        filled += rest[at] < 8 && patched[at] !== moved[at];
        if (zero) for (let c = 0; c < 4; c++) restDiff += rest[at - c] !== patched[at - c];
        if (rest[at] < 248 || patched[at] >= 128) continue;
        remaining++;
        const x = i % width, y = Math.floor(i / width);
        let edge = false;
        for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) {
          if (x + dx < 0 || x + dx >= width || y + dy < 0 || y + dy >= height ||
              rest[((y + dy) * width + x + dx) * 4 + 3] < 128) edge = true;
        }
        internal += !edge;
      }
      result.push({ angles, rawLoss, remaining, internal, filled, restDiff });
    }
    return result;
  }, {
    width, height, regions,
    layers: layers.layers.map(id => ({ id, origin: layers.offsets[id], src: uri(pages.get(id)) })),
    supplemental: uri(readSource('middle-rear-hidden-branches-v2')),
  });
  mkdirSync(output, { recursive: true });
  writeFileSync(resolve(output, 'audit.json'), JSON.stringify({ masterSha256: draft.masterSha256, rows }, null, 2) + '\n');
  console.log({ poses: rows.length, maximumRemaining: Math.max(...rows.map(row => row.remaining)) });
  if (rows.length !== 125 || rows.some(row => row.remaining > 3 || row.internal || row.filled || row.restDiff)) {
    throw Error('中龄冠层压力复核超出已归档结果');
  }
} finally {
  await browser.close();
}
