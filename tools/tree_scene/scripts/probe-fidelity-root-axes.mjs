import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { PNG } from 'pngjs';
import { chromium } from 'playwright';
const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/', import.meta.url);
mkdirSync(output, { recursive: true });
const { ageReferenceDraft: age } = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const ageReview = process.argv.includes('--age-review');
const candidateIndex = process.argv.indexOf('--seedling-candidate');
const candidatePath = candidateIndex < 0 ? null : process.argv[candidateIndex + 1];
const rootOnly = process.argv.includes('--root-only');
const middleCandidate = process.argv.includes('--middle-branches-candidate')
  ? age.middleLowBranchesCandidate : null;
if (candidateIndex >= 0 && (!candidatePath || !ageReview)) throw Error('幼苗候选需与 --age-review 同用');
if (rootOnly && !candidatePath) throw Error('根区试接须指定幼苗候选');
if (middleCandidate && (!ageReview || process.argv.includes('--age-authored'))) {
  throw Error('中龄低枝候选仅用于三龄静态对照，须指定 --age-review');
}
const load = file => PNG.sync.read(readFileSync(new URL(file, root)));
const seed = load(age.seedling.upper);
const rootSource = load(age.seedling.roots);
const [dx, dy] = age.seedling.rootTranslation;
const [first, last] = age.seedling.transitionRows;
// 使用登记的根颈过渡取样，保留上部源像素。
function blendRoots(image, roots, dx, dy) {
  for (let y = first; y < image.height; y++) {
    const t = Math.min(1, (y - first) / (last - first));
    const blend = t * t * (3 - 2 * t);
    for (let x = 0; x < image.width; x++) {
      const i = (y * image.width + x) * 4;
      const inRoot = x - dx >= 0 && x - dx < roots.width && y - dy >= 0 && y - dy < roots.height;
      const j = inRoot ? ((y - dy) * roots.width + x - dx) * 4 : 0;
      const from = image.data[i + 3] * (1 - blend);
      const to = inRoot ? roots.data[j + 3] * blend : 0;
      for (let channel = 0; channel < 3; channel++) {
        image.data[i + channel] = from + to
          ? (image.data[i + channel] * from + roots.data[j + channel] * to) / (from + to)
          : 0;
      }
      image.data[i + 3] = from + to;
    }
  }
}
blendRoots(seed, rootSource, dx, dy);
const sources = [seed, load(middleCandidate?.source ?? age.middle), load(age.mature)];
let reviewSources = sources;
let seedlingCandidate;
let registeredShortRoot = false;
if (candidatePath) {
  const bytes = readFileSync(candidatePath);
  const candidate = PNG.sync.read(bytes);
  const sameCanvas = candidate.width === seed.width && candidate.height === seed.height;
  let upperIntersection = 0, upperUnion = 0, joinIntersection = 0, joinUnion = 0;
  if (sameCanvas) {
    for (let y = 0; y < last; y++) for (let x = 0; x < seed.width; x++) {
      const offset = (y * seed.width + x) * 4 + 3;
      const a = seed.data[offset] >= 128, b = candidate.data[offset] >= 128;
      if (a || b) {
        if (y < first) upperUnion++;
        else joinUnion++;
      }
      if (a && b) {
        if (y < first) upperIntersection++;
        else joinIntersection++;
      }
    }
  }
  seedlingCandidate = {
    path: candidatePath, sha256: createHash('sha256').update(bytes).digest('hex'),
    size: [candidate.width, candidate.height], sameCanvas,
    upperMaskIoU: upperUnion ? upperIntersection / upperUnion : null,
    joinMaskIoU: joinUnion ? joinIntersection / joinUnion : null,
  };
  if (rootOnly) {
    registeredShortRoot = seedlingCandidate.sha256 === age.seedlingShortRootCandidate?.sha256;
    if (!sameCanvas || seedlingCandidate.joinMaskIoU < .95) throw Error('幼苗根颈未通过原位试接初检');
    const composite = new PNG({ width: seed.width, height: seed.height });
    seed.data.copy(composite.data);
    blendRoots(composite, candidate, 0, 0);
    const prefixLength = first * seed.width * 4;
    if (!composite.data.subarray(0, prefixLength).equals(seed.data.subarray(0, prefixLength))) {
      throw Error('幼苗试接改动了接合线以上的像素');
    }
    seedlingCandidate.upperChanged = 0;
    writeFileSync(new URL(registeredShortRoot ? '幼苗短根候选接合.png' : '幼苗根区候选接合.png', output), PNG.sync.write(composite));
    reviewSources = [composite, ...sources.slice(1)];
  } else {
    reviewSources = [candidate, ...sources.slice(1)];
  }
}
function alphaBounds({ width, height, data }) {
  let left = width, top = height, right = 0, bottom = 0;
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    if (data[(y * width + x) * 4 + 3] < 128) continue;
    left = Math.min(left, x);
    top = Math.min(top, y);
    right = Math.max(right, x + 1);
    bottom = Math.max(bottom, y + 1);
  }
  if (right <= left || bottom <= top) throw Error('年龄参考未找到实体区域');
  return [left, top, right - left, bottom - top];
}

async function renderAgeReview(browser) {
  const bounds = reviewSources.map(alphaBounds);
  const images = reviewSources.map(image => PNG.sync.write(image).toString('base64'));
  if (!candidatePath) writeFileSync(new URL('幼苗根颈接合原像素.png', output), Buffer.from(images[0], 'base64'));
  const basePrefix = registeredShortRoot ? '三年龄三底-幼苗短根候选'
    : rootOnly ? '三年龄三底-幼苗根区候选' : candidatePath ? '三年龄三底-幼苗候选' : '三年龄三底';
  const prefix = middleCandidate ? basePrefix + '-中龄低枝候选' : basePrefix;
  const report = [];
  for (const deviceScaleFactor of [1, 3]) {
    const page = await browser.newPage({ viewport: { width: 1080, height: 1200 }, deviceScaleFactor });
    await page.setContent('<body style="margin:0"><canvas></canvas>');
    const rows = await page.evaluate(async ({ images, bounds, dpr }) => {
      const sheet = document.querySelector('canvas');
      sheet.style.width = '1080px';
      sheet.style.height = '1200px';
      sheet.width = 1080 * dpr;
      sheet.height = 1200 * dpr;
      const ctx = sheet.getContext('2d');
      const labels = ['幼苗', '中龄', '成熟'];
      const stats = [];
      for (const [column, src] of images.entries()) {
        const image = new Image();
        image.src = 'data:image/png;base64,' + src;
        await image.decode();
        const [x, y, width, height] = bounds[column];
        const scale = Math.min([160, 260, 330][column] / height, 340 / width) * dpr;
        const cell = document.createElement('canvas');
        cell.width = 360 * dpr;
        cell.height = 400 * dpr;
        const layer = cell.getContext('2d');
        layer.imageSmoothingQuality = 'high';
        const ground = 365 * dpr;
        layer.drawImage(image, cell.width / 2 - (x + width / 2) * scale,
          ground - (y + height) * scale, image.width * scale, image.height * scale);
        const pixels = layer.getImageData(0, 0, cell.width, cell.height).data;
        const contact = [];
        for (let row = 1; row <= 6; row++) {
          let solid = 0, visible = 0;
          for (let dy = 0; dy < dpr; dy++) for (let px = 0; px < cell.width; px++) {
            const alpha = pixels[((ground - row * dpr + dy) * cell.width + px) * 4 + 3];
            if (alpha >= 128) solid++;
            if (alpha >= 8) visible++;
          }
          contact.push({ logicalRow: row, solid, visible });
        }
        stats.push({ label: labels[column], contact, renderedHeight: height * scale / dpr });
        for (const [row, color] of ['#101010', '#fff', '#f5ead0'].entries()) {
          const dx = column * cell.width, dy = row * cell.height;
          ctx.fillStyle = color;
          ctx.fillRect(dx, dy, cell.width, cell.height);
          ctx.drawImage(cell, dx, dy);
          ctx.fillStyle = row === 0 ? '#ddd' : '#583c2b';
          ctx.font = 15 * dpr + 'px sans-serif';
          ctx.fillText(labels[column], dx + 14 * dpr, dy + 25 * dpr);
        }
      }
      return stats;
    }, { images, bounds, dpr: deviceScaleFactor });
    await page.screenshot({ path: fileURLToPath(new URL(prefix + '-DPR' + deviceScaleFactor + '.png', output)) });
    report.push({ dpr: deviceScaleFactor, bounds, rows });
    await page.close();
  }
  const middleSource = middleCandidate?.source ?? age.middle;
  const middleSha256 = createHash('sha256').update(readFileSync(new URL(middleSource, root))).digest('hex');
  writeFileSync(new URL(prefix + '.json', output), JSON.stringify({ seedlingCandidate, middleSource, middleSha256, densities: report }, null, 2) + '\n');
}
const registeredRoot = rootOnly && seedlingCandidate.sha256 === age.seedlingRootCandidate?.sha256;
const referenceAxes = age.rootAxisReference.map((row, index) =>
  index === 1 && middleCandidate ? { ...row, ...middleCandidate.rootAxis } :
  index !== 0 ? row : registeredShortRoot
    ? { ...row, left: age.seedlingShortRootCandidate.leftAxis, right: age.seedlingShortRootCandidate.rightAxis }
    : registeredRoot ? { ...row, right: age.seedlingRootCandidate.rightAxis } : row);
const audit = referenceAxes.map(({ label, left, right }, index) => {
  const { width, height, data } = (rootOnly ? reviewSources : sources)[index];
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
const ageAuthored = process.argv.includes('--age-authored');
if (ageAuthored && !registeredRoot) throw Error('三年龄手绘截面要求已登记的新幼苗根区');
function axisCrossing(edges, axis) {
  const orientation = ([ax, ay], [bx, by], [px, py]) => (bx - ax) * (py - ay) - (by - ay) * (px - ax);
  const [a, b] = edges;
  let traversed = 0;
  for (const [index, d] of axis.slice(1).entries()) {
    const c = axis[index];
    const length = Math.hypot(d[0] - c[0], d[1] - c[1]);
    const start = orientation(a, b, c), end = orientation(a, b, d);
    if (start * end < 0 && orientation(c, d, a) * orientation(c, d, b) < 0) {
      return { distance: traversed + length * start / (start - end), direction: Math.sign(start) };
    }
    traversed += length;
  }
  return null;
}
const sectionDrafts = [
  ageAuthored ? age.seedlingRootSectionsDraft : null,
  ageAuthored ? age.middleRootSectionsDraft : null,
  age.matureRootSectionsDraft,
];
const sectionsByAge = sectionDrafts.map((draft, index) => draft && Object.entries(draft).map(([side, entries]) => {
  const { width, height, data } = (rootOnly ? reviewSources : sources)[index];
  let previousDistance = -1;
  const sections = entries.map(({ edges, visibility }) => {
    const [[x, y], [endX, endY]] = edges;
    const span = Math.hypot(endX - x, endY - y);
    if (span === 0) throw Error('手绘截面不能为零宽');
    const steps = Math.ceil(span);
    const alpha = Array.from({ length: steps + 1 }, (_, i) => {
      const px = Math.round(x + (endX - x) * i / steps), py = Math.round(y + (endY - y) * i / steps);
      if (px < 0 || py < 0 || px >= width || py >= height) throw Error('手绘截面越界');
      return data[(py * width + px) * 4 + 3];
    });
    const crossing = axisCrossing(edges, referenceAxes[index][side]);
    const minAlpha = Math.min(...alpha);
    if (!crossing || crossing.distance <= previousDistance || minAlpha < 128) {
      throw Error('手绘截面未按顺序穿过对应实体根轴 ' + side + ' ' + JSON.stringify({ edges, crossing, minAlpha }));
    }
    previousDistance = crossing.distance;
    return { edges, visibility, span, ...crossing, minAlpha, endpointAlpha: [alpha[0], alpha.at(-1)] };
  });
  return { side, sections };
}));
if (ageAuthored) {
  for (const side of [0, 1]) {
    const directions = new Set(sectionsByAge.flatMap(row => row[side].sections.map(section => section.direction)));
    if (directions.size !== 1) throw Error(sectionsByAge[0][side].side + ' 主根截面端点顺序在不同年龄间不一致');
  }
}
const baseOutputName = ageAuthored ? '三年龄双主根手绘截面' : authored ? '成熟双主根手绘截面'
  : registeredShortRoot ? '三年龄根轴横截面-幼苗短根候选'
  : rootOnly ? '三年龄根轴横截面-幼苗根区候选' : '三年龄根轴横截面';
const outputName = middleCandidate ? baseOutputName + '-中龄低枝候选' : baseOutputName;
const browser = await chromium.launch({ channel: 'chrome' });
try {
  if (ageReview) await renderAgeReview(browser);
  const page = await browser.newPage({ viewport: { width: 900, height: 750 } });
  await page.setContent('<body style="margin:0;background:#f5ead0"><canvas width="900" height="750"></canvas>');
  await page.evaluate(async ({ images, rows, audit, authored, sectionsByAge }) => {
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
          for (const { edges } of sectionsByAge[i]?.[index].sections ?? []) {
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
  }, { images: (rootOnly ? reviewSources : sources).map(png => PNG.sync.write(png).toString('base64')),
    rows: referenceAxes, audit, authored: authored || ageAuthored, sectionsByAge });
  await page.screenshot({ path: fileURLToPath(new URL(outputName + '.png', output)) });
} finally {
  await browser.close();
}
writeFileSync(new URL(outputName + '.json', output),
  JSON.stringify(ageAuthored ? sectionsByAge : authored ? sectionsByAge[2] : audit, null, 2) + '\n');
console.log(JSON.stringify(audit.map(({ label, axes }) => ({ label, axes: axes.map(({ side, samples, minAlpha, gaps }) =>
  ({ side, samples, minAlpha, gaps: gaps.length })) }))));
if (audit.some(row => row.axes.some(axis => axis.gaps.length))) throw Error('根轴穿过低透明度区域');
