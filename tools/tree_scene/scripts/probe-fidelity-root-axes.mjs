import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { PNG } from 'pngjs';
import { chromium } from 'playwright';
const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/', import.meta.url);
mkdirSync(output, { recursive: true });
const { ageReferenceDraft: age } = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const load = file => PNG.sync.read(readFileSync(new URL(file, root)));
const seed = load(age.seedling.upper);
const rootSource = load(age.seedling.roots);
const [dx, dy] = age.seedling.rootTranslation;
const [first, last] = age.seedling.transitionRows;
// 使用登记的根颈过渡取样，保留上部源像素。
for (let y = first; y < seed.height; y++) {
  const t = Math.min(1, (y - first) / (last - first));
  const blend = t * t * (3 - 2 * t);
  for (let x = 0; x < seed.width; x++) {
    const i = (y * seed.width + x) * 4;
    const inRoot = x - dx >= 0 && x - dx < rootSource.width && y - dy >= 0 && y - dy < rootSource.height;
    const j = inRoot ? ((y - dy) * rootSource.width + x - dx) * 4 : 0;
    const from = seed.data[i + 3] * (1 - blend);
    const to = inRoot ? rootSource.data[j + 3] * blend : 0;
    for (let channel = 0; channel < 3; channel++) {
      seed.data[i + channel] = from + to
        ? (seed.data[i + channel] * from + rootSource.data[j + channel] * to) / (from + to)
        : 0;
    }
    seed.data[i + 3] = from + to;
  }
}
const sources = [seed, load(age.middle), load(age.mature)];
const audit = age.rootAxisReference.map(({ label, left, right }, index) => {
  const { width, height, data } = sources[index];
  return { label, axes: [left, right].map((points, side) => {
    let samples = 0;
    let minAlpha = 255;
    const gaps = [];
    const crossSections = [];
    for (let j = 1; j < points.length; j++) {
      const [x, y] = points[j - 1];
      const [endX, endY] = points[j];
      const length = Math.hypot(endX - x, endY - y);
      const steps = Math.ceil(length);
      const center = [(x + endX) / 2, (y + endY) / 2];
      const normal = [(y - endY) / length, (endX - x) / length];
      const edges = [-1, 1].map(sign => {
        for (let distance = 0; distance <= 96; distance++) {
          const xx = Math.round(center[0] + sign * distance * normal[0]);
          const yy = Math.round(center[1] + sign * distance * normal[1]);
          if (xx < 0 || xx >= width || yy < 0 || yy >= height) return { distance, reason: 'image-edge' };
          if (data[(yy * width + xx) * 4 + 3] < 128) return { distance, reason: 'transparent' };
        }
        return { distance: 96, reason: 'limit' };
      });
      crossSections.push({ center, normal, edges, visibleSpan: edges[0].distance + edges[1].distance });
      for (let k = 0; k <= steps; k++) {
        const px = Math.round(x + (endX - x) * k / steps);
        const py = Math.round(y + (endY - y) * k / steps);
        if (px < 0 || px >= width || py < 0 || py >= height) throw Error('根轴取样越界');
        const alpha = data[(py * width + px) * 4 + 3];
        minAlpha = Math.min(minAlpha, alpha);
        samples++;
        if (alpha < 128) gaps.push([px, py]);
      }
    }
    return { side: side === 0 ? 'left' : 'right', samples, minAlpha, gaps, crossSections };
  }) };
});
const authored = process.argv.includes('--authored');
function crossesAxis(edges, axis) {
  const orientation = ([ax, ay], [bx, by], [px, py]) => (bx - ax) * (py - ay) - (by - ay) * (px - ax);
  const [a, b] = edges;
  return axis.slice(1).some((d, index) => {
    const c = axis[index];
    return orientation(a, b, c) * orientation(a, b, d) < 0
      && orientation(c, d, a) * orientation(c, d, b) < 0;
  });
}
const sections = Object.entries(age.matureRootSectionsDraft).map(([side, entries]) => ({
  side,
  sections: entries.map(({ edges, visibility }) => {
    const [[x, y], [endX, endY]] = edges;
    const { width, height, data } = sources[2];
    const alpha = edges.map(([px, py]) => {
      if (px < 0 || py < 0 || px >= width || py >= height) throw Error('手绘截面越界');
      return data[(py * width + px) * 4 + 3];
    });
    if (!crossesAxis(edges, age.rootAxisReference[2][side])) throw Error('手绘截面未穿过对应主根轴 ' + side + ' ' + JSON.stringify(edges));
    return { edges, visibility, span: Math.hypot(endX - x, endY - y), endpointAlpha: alpha };
  }),
}));
const outputName = authored ? '成熟双主根手绘截面' : '三年龄根轴横截面';
const browser = await chromium.launch({ channel: 'chrome' });
try {
  const page = await browser.newPage({ viewport: { width: 900, height: 750 } });
  await page.setContent('<body style="margin:0;background:#f5ead0"><canvas width="900" height="750"></canvas>');
  await page.evaluate(async ({ images, rows, audit, authored, sections }) => {
    const ctx = document.querySelector('canvas').getContext('2d');
    for (const [i, { label, crop: [x, y, w, h], left, right }] of rows.entries()) {
      const image = new Image();
      image.src = 'data:image/png;base64,' + images[i];
      await image.decode();
      const scale = Math.min(850 / w, 215 / h);
      const offsetX = (900 - w * scale) / 2;
      const offsetY = i * 250 + 26;
      ctx.drawImage(image, x, y, w, h, offsetX, offsetY, w * scale, h * scale);
      ctx.fillStyle = '#573722';
      ctx.font = '16px sans-serif';
      ctx.fillText(label, 16, i * 250 + 20);
      for (const [index, points] of [left, right].entries()) {
        ctx.strokeStyle = index ? '#e963aa' : '#26b9ff';
        ctx.lineWidth = 2;
        ctx.beginPath();
        for (const [px, py] of points) ctx.lineTo(offsetX + (px - x) * scale, offsetY + (py - y) * scale);
        ctx.stroke();
        ctx.lineWidth = 1;
        if (authored) {
          if (i !== 2) continue;
          for (const { edges } of sections[index].sections) {
            ctx.beginPath();
            for (const [px, py] of edges) {
              const sx = offsetX + (px - x) * scale;
              const sy = offsetY + (py - y) * scale;
              ctx.lineTo(sx, sy);
            }
            ctx.stroke();
          }
          continue;
        }
        for (const { center, normal, edges } of audit[i].axes[index].crossSections) {
          ctx.setLineDash(edges.some(edge => edge.reason !== 'transparent') ? [3, 3] : []);
          ctx.beginPath();
          for (const [side, edge] of edges.entries()) {
            const direction = side ? 1 : -1;
            ctx.lineTo(offsetX + (center[0] - x + direction * edge.distance * normal[0]) * scale,
              offsetY + (center[1] - y + direction * edge.distance * normal[1]) * scale);
          }
          ctx.stroke();
        }
        ctx.setLineDash([]);
      }
    }
  }, { images: sources.map(png => PNG.sync.write(png).toString('base64')), rows: age.rootAxisReference, audit, authored, sections });
  await page.screenshot({ path: fileURLToPath(new URL(outputName + '.png', output)) });
} finally {
  await browser.close();
}
writeFileSync(new URL(outputName + '.json', output), JSON.stringify(authored ? sections : audit, null, 2) + '\n');
console.log(JSON.stringify(audit.map(({ label, axes }) => ({ label, axes: axes.map(({ side, samples, minAlpha, gaps }) =>
  ({ side, samples, minAlpha, gaps: gaps.length })) }))));
if (audit.some(row => row.axes.some(axis => axis.gaps.length))) throw Error('根轴穿过低透明度区域');
