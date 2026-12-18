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
const mature = process.argv.includes('--mature');
const age = mature ? 'mature' : 'middle';
const visible = layout[age + 'ReferenceVisibleLayers'];
const draft = layout[age + 'ReferenceHiddenExtensionsDraft'];
const aligned = mature ? !process.argv.includes('--original') : process.argv.includes('--aligned');
const radius = aligned ? draft.donorAlignment.radiusPx : 0;
const output = resolve(process.argv.slice(2).find(a => !a.startsWith('--')) ??
  'build/qa/fidelity-execution-baseline/' + age + '-canopy-joint-audit' +
    (mature && !radius ? '-original' : !mature && radius ? '-aligned' : ''));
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
const settings = mature ? {} : {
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
      const edge = region.lowerEdge;
      const limit = edge?.y[x + ox - edge.startX] ?? height;
      const portion = y + oy < limit && inside(region.activityOutline, x + ox + 0.5, y + oy + 0.5) ? active : fixed;
      png.data.copy(portion.data, to, from, from + 4);
    }
  }
  return {
    id: region.id, pivot: region.pivot, active: uri(PNG.sync.write(active)), fixed: uri(PNG.sync.write(fixed)),
    align: draft.donorAlignment.regions.includes(region.id),
    donors: region.donors.map(d => ({src: uri(readSource(d.sourceId)), rect: d.referenceRect, offset: d.offset})),
    warp: settings[region.id],
  };
});

const browser = await chromium.launch({ channel: 'chrome' });
try {
  const tab = await browser.newPage();
  const {rows, samples, atlas} = await tab.evaluate(async ({ width, height, layers, regions, supplemental, radius }) => {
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
      for (const donor of region.donors) {
        const [x, y, w, h] = donor.rect;
        const [dx, dy] = donor.offset;
        donorContext.drawImage(await decode(donor.src), x + dx, y + dy, w, h);
      }
      const active = await decode(region.active);
      const activeContext = context();
      activeContext.drawImage(active, 0, 0);
      return { ...region, active, fixed: await decode(region.fixed), donor: rgba(donorContext),
        pixels: rgba(activeContext), frames: new Map() };
    }));
    const rear = inputs.find(input => input.id === 'rear-crown');
    const extra = context(width, height, false);
    if (supplemental) extra.drawImage(await decode(supplemental), ...rear.donors[0].rect);
    const extraData = rgba(extra);
    // 先合入后冠补稿，配准时才能从同一枝颈的补稿邻域取到完整木纹。
    if (radius && supplemental) {
      for (let i = 3; i < extraData.length; i += 4) {
        if (rear.donor[i] < 128 && extraData[i] > rear.donor[i]) {
          rear.donor.set(extraData.subarray(i - 3, i + 1), i - 3);
        }
      }
    }
    // 只为实体内部的欠覆盖点找同一区域的邻近供体，固定在母稿 UV，不逐帧改变取样位置。
    for (const input of inputs) {
      if (!radius || !input.align) continue;
      const original = input.donor;
      const aligned = original.slice();
      for (let at = 3; at < original.length; at += 4) {
        if (input.pixels[at] < 8 || original[at] >= 248) continue;
        let best = at, score = original[at];
        for (let y = -radius; y <= radius; y++) for (let x = -radius; x <= radius; x++) {
          const d = x * x + y * y;
          if (d > radius * radius) continue;
          const index = at + 4 * (y * width + x);
          const weight = original[index] - d;
          if (weight > score) { best = index; score = weight; }
        }
        aligned.set(original.subarray(best - 3, best + 1), at - 3);
      }
      input.donor = aligned;
    }

    // 每行一个局部冠域，四列依次为活动叶、后景、前景、配准供体。图集与角度无关。
    const tile = 320;
    const sheet = context(4 * tile, inputs.length * tile);
    const slots = inputs.map((input, i) => {
      const xs = [], ys = [];
      for (let p = 0; p < width * height; p++) {
        if (!input.pixels[p * 4 + 3]) continue;
        xs.push(p % width);
        ys.push(Math.floor(p / width));
      }
      const start = (points, size) => Math.max(0, Math.min(size - tile,
        Math.floor((Math.min(...points) + Math.max(...points) - tile) / 2)));
      const x = start(xs, width), y = start(ys, height);
      const targetY = i * tile;
      function place(image, col, ox = 0, oy = 0) {
        sheet.save();
        sheet.beginPath();
        sheet.rect(col * tile, targetY, tile, tile);
        sheet.clip();
        sheet.drawImage(image, col * tile + ox - x, targetY + oy - y);
        sheet.restore();
      }
      place(input.active, 0);
      let col = 1;
      for (const page of pages) {
        if (page.id === input.id) {
          place(input.fixed, col);
          col = 2;
        } else place(page.image, col, ...page.origin);
      }
      const donor = sheet.createImageData(tile, tile);
      for (let j = 0; j < tile * tile; j++) {
        const at = ((y + Math.floor(j / tile)) * width + x + j % tile) * 4;
        const src = input === rear && extraData[at + 3] > input.donor[at + 3] &&
          input.donor[at + 3] < 128 ? extraData : input.donor;
        donor.data.set(src.subarray(at, at + 4), j * 4);
      }
      sheet.putImageData(donor, 3 * tile, targetY);
      return {id: input.id, origin: [x,y], pivot: input.pivot,
        radii: input.warp ? [input.warp.fixedRadius, input.warp.fullRadius] : [0, 1]};
    });
    const atlas = {tile, slots, png: sheet.canvas.toDataURL()};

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

    const result = [], samples = {};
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
      const [left, top, w, h] = rear.donors[0].rect;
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
      // 诊断样帧只用于复核实际发育网格投影，不导入运行时。
      if (angles.join() === '8,-8,4' || angles.join() === '-8,8,-8') {
        samples[angles.join('_')] = combined.canvas.toDataURL();
      }
      let rawLoss = 0, remaining = 0, internal = 0, filled = 0, restDiff = 0;
      const gaps = inputs.map(() => 0);
      const locations = [];
      const zero = angles.every(angle => angle === 0);
      for (let i = 0; i < width * height; i++) {
        const at = i * 4 + 3;
        rawLoss += rest[at] >= 248 && moved[at] < 128;
        filled += rest[at] < 8 && patched[at] !== moved[at];
        if (zero) for (let c = 0; c < 4; c++) restDiff += rest[at - c] !== patched[at - c];
        if (rest[at] < 248 || patched[at] >= 128) continue;
        remaining++;
        const x = i % width, y = Math.floor(i / width);
        if (angles.filter(Boolean).length === 1) locations.push([x,y]);
        let edge = false;
        for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) {
          if (x + dx < 0 || x + dx >= width || y + dy < 0 || y + dy >= height ||
              rest[((y + dy) * width + x + dx) * 4 + 3] < 128) edge = true;
        }
        internal += !edge;
        if (!edge) {
          const owner = inputs.findIndex(input => input.pixels[at] >= 248);
          if (owner >= 0) gaps[owner]++;
        }
      }
      result.push({ angles, rawLoss, remaining, internal, filled, restDiff, gaps, locations });
    }
    return {rows: result, samples, atlas};
  }, {
    width, height, regions, radius,
    layers: layers.layers.map(id => ({ id, origin: layers.offsets[id], src: uri(pages.get(id)) })),
    supplemental: mature ? null : uri(readSource(draft.rearSupplement)),
  });
  mkdirSync(output, { recursive: true });
  const {png, ...meta} = atlas;
  writeFileSync(resolve(output, 'canopy.png'), Buffer.from(png.split(',')[1], 'base64'));
  writeFileSync(resolve(output, 'canopy.json'), JSON.stringify({...meta, masterSha256: draft.masterSha256}, null, 2));
  for (const [name, src] of Object.entries(samples)) {
    writeFileSync(resolve(output, name + '.png'), Buffer.from(src.split(',')[1], 'base64'));
  }
  writeFileSync(resolve(output, 'audit.json'), JSON.stringify({ masterSha256: draft.masterSha256, radius, rows }, null, 2) + '\n');
  console.log({ poses: rows.length, maximumRemaining: Math.max(...rows.map(row => row.remaining)) });
  if (rows.length !== 125 || rows.some(row => row.remaining > 3 || row.internal || row.filled || row.restDiff)) {
    throw Error(age + ' 冠层压力复核仍有内部缺口、轮廓超限或原位差异');
  }
} finally {
  await browser.close();
}
