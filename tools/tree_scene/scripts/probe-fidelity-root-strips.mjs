import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { PNG } from 'pngjs';
import { chromium } from 'playwright';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const source = readFileSync(new URL(layout.masterPath, root));
if (createHash('sha256').update(source).digest('hex') !== layout.masterSha256) throw Error('母稿哈希不符');
const master = PNG.sync.read(source);

function area([ax, ay], [bx, by], [cx, cy]) {
  return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);
}

const strips = Object.entries(layout.ageReferenceDraft.matureRootSectionsDraft).map(([side, sections]) => {
  const vertices = sections.flatMap(section => section.edges);
  const triangles = [];
  for (let i = 0; i < vertices.length - 2; i += 2) triangles.push([i, i + 1, i + 2], [i + 1, i + 3, i + 2]);
  const signedAreas = triangles.map(indices => area(...indices.map(index => vertices[index])));
  if (signedAreas.some(value => value === 0 || Math.sign(value) !== Math.sign(signedAreas[0]))) {
    throw Error(side + ' 根带静态翻折');
  }
  return { side, vertices, triangles, signedAreas, pixels: 0, transparentSamples: 0 };
});

const owners = new Uint8Array(master.width * master.height);
for (const [index, strip] of strips.entries()) {
  const [xs, ys] = [0, 1].map(axis => strip.vertices.map(point => point[axis]));
  const sign = Math.sign(strip.signedAreas[0]);
  for (let y = Math.min(...ys); y <= Math.max(...ys); y++) {
    for (let x = Math.min(...xs); x <= Math.max(...xs); x++) {
      const p = [x + 0.5, y + 0.5];
      if (!strip.triangles.some(indices => {
        const [a, b, c] = indices.map(i => strip.vertices[i]);
        return sign * area(a, b, p) >= 0 && sign * area(b, c, p) >= 0 && sign * area(c, a, p) >= 0;
      })) continue;
      const pixel = y * master.width + x;
      if (owners[pixel]) throw Error('两条根带重叠于 ' + x + ',' + y);
      owners[pixel] = index + 1;
      strip.pixels++;
      if (master.data[pixel * 4 + 3] < 128) strip.transparentSamples++;
    }
  }
}

mkdirSync(output, { recursive: true });
const crop = [350, 950, 360, 240];
const elastic = process.argv.includes('--elastic');
const fields = [{ center: [427, 1080], radius: 56 }, { center: [620, 1100], radius: 54 }];
const [leftField, rightField] = fields;
if (Math.hypot(...leftField.center.map((value, i) => value - rightField.center[i])) <= leftField.radius + rightField.radius) {
  throw Error('双主根位移场相交');
}
for (const { center, radius } of fields) {
  if (center.some((value, i) => value - radius < crop[i] || value + radius >= crop[i] + crop[i + 2])) {
    throw Error('位移场触及审查裁片边界');
  }
}
const displacement = ([x, y], dx, dy) => {
  for (const [index, { center: [cx, cy], radius }] of fields.entries()) {
    const distance = Math.hypot(x - cx, y - cy);
    if (distance >= radius) continue;
    const progress = 1 - distance / radius;
    const weight = progress ** 2 * (3 - 2 * progress);
    return [(index ? -dx : dx) * weight, dy * weight];
  }
  return [0, 0];
};

function sampleElastic(frame, dx, dy) {
  const [left, top, width, height] = crop;
  for (let y = top; y < top + height; y++) {
    for (let x = left; x < left + width; x++) {
      const [shiftX, shiftY] = displacement([x, y], dx, dy);
      if (!shiftX && !shiftY) continue;
      const sx = x - shiftX;
      const sy = y - shiftY;
      const rgba = [0, 0, 0, 0];
      const x0 = Math.floor(sx);
      const y0 = Math.floor(sy);
      for (let yy = y0; yy <= y0 + 1; yy++) {
        for (let xx = x0; xx <= x0 + 1; xx++) {
          const i = (yy * master.width + xx) * 4;
          const alpha = master.data[i + 3] * (1 - Math.abs(sx - xx)) * (1 - Math.abs(sy - yy));
          rgba[3] += alpha;
          for (let c = 0; c < 3; c++) rgba[c] += master.data[i + c] * alpha;
        }
      }
      const i = (y * master.width + x) * 4;
      frame.data[i + 3] = Math.round(rgba[3]);
      for (let c = 0; c < 3; c++) frame.data[i + c] = rgba[3] ? Math.round(rgba[c] / rgba[3]) : 0;
    }
  }
}
const poses = [[-8, 3], [0, 0], [8, -3]].map(([dx, dy]) => {
  const frame = new PNG({ width: master.width, height: master.height });
  master.data.copy(frame.data);
  const touched = new Uint8Array(owners.length);
  const exposed = [];
  const filledOpenings = [];
  if (elastic) sampleElastic(frame, dx, dy);
  else {
    for (let pixel = 0; pixel < owners.length; pixel++) {
      if (owners[pixel]) frame.data.writeUInt32LE(0, pixel * 4);
    }
    for (let pixel = 0; pixel < owners.length; pixel++) {
      const owner = owners[pixel];
      if (!owner) continue;
      const x = pixel % master.width + (owner === 1 ? dx : -dx);
      const y = Math.floor(pixel / master.width) + dy;
      const target = y * master.width + x;
      if (x < 0 || y < 0 || x >= master.width || y >= master.height || touched[target]) {
        throw Error('根带位移越界或重叠');
      }
      touched[target] = owner;
      frame.data.writeUInt32LE(master.data.readUInt32LE(pixel * 4), target * 4);
    }
  }
  const gradientBound = 1.5 * Math.hypot(dx, dy) / Math.min(...fields.map(field => field.radius));
  if (elastic && gradientBound >= 1) throw Error('连续取样映射可能翻折');
  let changed = 0;
  for (let pixel = 0; pixel < owners.length; pixel++) {
    const offset = pixel * 4;
    if (frame.data.readUInt32LE(offset) !== master.data.readUInt32LE(offset)) changed++;
    const before = master.data[offset + 3];
    const after = frame.data[offset + 3];
    if (before >= 128 && after < 8) exposed.push([pixel % master.width, Math.floor(pixel / master.width)]);
    if (before < 8 && after >= 128) filledOpenings.push([pixel % master.width, Math.floor(pixel / master.width)]);
  }
  if ((!dx && changed) || (dx && (!changed || !elastic && !exposed.length))) throw Error('未取得预期根带对照');
  return { dx, dy, changed, exposed, filledOpenings, gradientBound: elastic ? gradientBound : null, frame };
});

const browser = await chromium.launch({ channel: 'chrome' });
try {
  const page = await browser.newPage({ viewport: { width: 1080, height: 480 } });
  await page.evaluate(async ({ source, strips, crop, poses }) => {
    const image = new Image();
    image.src = 'data:image/png;base64,' + source;
    await image.decode();
    const [x, y, w, h] = crop;
    const canvas = document.createElement('canvas');
    canvas.width = w * 3;
    canvas.height = h * 2;
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#f5ead0';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.drawImage(image, x, y, w, h, 0, 0, w, h);
    ctx.drawImage(image, x, y, w, h, w, 0, w, h);
    for (const [i, strip] of strips.entries()) {
      const outline = strip.vertices.filter((_, j) => j % 2 === 0)
        .concat(strip.vertices.filter((_, j) => j % 2 === 1).reverse());
      const path = offset => {
        ctx.beginPath();
        for (const [px, py] of outline) ctx.lineTo(px - x + offset, py - y);
        ctx.closePath();
      };
      ctx.strokeStyle = i ? '#ff669c' : '#25d5ff';
      path(w);
      ctx.stroke();
      ctx.save();
      path(w * 2);
      ctx.clip();
      ctx.drawImage(image, x, y, w, h, w * 2, 0, w, h);
      ctx.restore();
    }
    for (const [column, pose] of poses.entries()) {
      const rendered = new Image();
      rendered.src = 'data:image/png;base64,' + pose.image;
      await rendered.decode();
      ctx.drawImage(rendered, x, y, w, h, column * w, h, w, h);
      for (const [points, color] of [[pose.exposed, '#e938a8a0'], [pose.filledOpenings, '#ffcf22c9']]) {
        ctx.fillStyle = color;
        for (const [px, py] of points) ctx.fillRect(column * w + px - x, h + py - y, 1, 1);
      }
    }
    document.body.style.margin = '0';
    document.body.append(canvas);
  }, { source: source.toString('base64'), strips, crop, poses: poses.map(({ frame, ...sample }) => ({
    ...sample, image: PNG.sync.write(frame).toString('base64'),
  })) });
  await page.screenshot({ path: fileURLToPath(new URL((elastic ? '成熟双主根连续形变' : '成熟双主根位移露底') + '.png', output)) });
} finally {
  await browser.close();
}
const result = { elastic, fields, masterSha256: layout.masterSha256, strips, poses: poses.map(({ frame, ...sample }) => sample) };
writeFileSync(new URL((elastic ? '成熟双主根连续形变' : '成熟双主根位移露底') + '.json', output), JSON.stringify(result) + '\n');
console.log(JSON.stringify(poses.map(({dx, dy, changed, exposed, filledOpenings}) =>
  ({ dx, dy, changed, exposed: exposed.length, filledOpenings: filledOpenings.length }))));
