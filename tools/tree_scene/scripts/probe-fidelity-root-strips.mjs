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
const browser = await chromium.launch({ channel: 'chrome' });
try {
  const page = await browser.newPage({ viewport: { width: 1080, height: 240 } });
  await page.evaluate(async ({ source, strips, crop }) => {
    const image = new Image();
    image.src = 'data:image/png;base64,' + source;
    await image.decode();
    const [x, y, w, h] = crop;
    const canvas = document.createElement('canvas');
    canvas.width = w * 3;
    canvas.height = h;
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#f5ead0';
    ctx.fillRect(0, 0, canvas.width, h);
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
    document.body.style.margin = '0';
    document.body.append(canvas);
  }, { source: source.toString('base64'), strips, crop });
  await page.screenshot({ path: fileURLToPath(new URL('成熟双主根根带审查.png', output)) });
} finally {
  await browser.close();
}
const result = { masterSha256: layout.masterSha256, strips };
writeFileSync(new URL('成熟双主根根带审查.json', output), JSON.stringify(result, null, 2) + '\n');
console.log(JSON.stringify(strips.map(({ side, signedAreas, pixels, transparentSamples }) =>
  ({ side, signedAreas, pixels, transparentSamples }))));
