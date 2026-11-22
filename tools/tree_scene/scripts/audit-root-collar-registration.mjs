import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { PNG } from 'pngjs';

const args = process.argv.slice(2);
const seamIndex = args.indexOf('--seams');
const [leftPath, rightPath, stripPath, ...otherStrips] = seamIndex < 0 ? args : args.slice(0, seamIndex);
const seams = seamIndex < 0 ? [] : args.slice(seamIndex + 1);
const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const collar = layout.detailSourceDraft.regions.find(region => region.id === 'root-collar');
const reference = PNG.sync.read(readFileSync(new URL(collar.source, root)));
if (!leftPath || !rightPath) throw Error('请传入左右根颈补绘 PNG，或使用 --reference-strip <输出 PNG>');
if (leftPath === '--reference-strip' || leftPath === '--reference-seam') {
  const seam = leftPath === '--reference-seam';
  const column = stripPath === undefined && !seam ? 3 : Number(stripPath);
  if (!Number.isInteger(column) || column < (seam ? 1 : 0) || column > 3) {
    throw Error('窄带列号须为 0 至 3，接缝编号须为 1 至 3');
  }
  const start = column / 4 - (seam ? .125 : 0);
  const x = Math.round(reference.width * start);
  const right = Math.round(reference.width * (start + .25));
  const crop = new PNG({ width: right - x, height: reference.height });
  PNG.bitblt(reference, crop, x, 0, crop.width, crop.height, 0, 0);
  writeFileSync(rightPath, PNG.sync.write(crop));
  process.exit(0);
}

function sampled(image, x, y) {
  const channels = [0, 0, 0, 0];
  for (const dy of [-.006, 0, .006]) for (const dx of [-.006, 0, .006]) {
    const u = Math.floor((x + dx) * image.width);
    const v = Math.floor((y + dy) * image.height);
    if (u < 0 || v < 0 || u >= image.width || v >= image.height) continue;
    const i = (v * image.width + u) * 4;
    for (let c = 0; c < 4; c++) channels[c] += image.data[i + c] / 9;
  }
  return channels;
}

function grid(image, columns = 192, rows = 144) {
  const data = [];
  for (let y = 0; y < rows; y++) for (let x = 0; x < columns; x++) {
    data.push(sampled(image, (x + .5) / columns, (y + .5) / rows));
  }
  return (x, y) => x < 0 || y < 0 || x >= 1 || y >= 1
    ? [0, 0, 0, 0] : data[Math.floor(y * rows) * columns + Math.floor(x * columns)];
}

const base = grid(reference);
function evaluate(source, bounds, target, stride) {
  let shared = 0, union = 0, error = 0;
  for (let y = 0; y < stride; y++) for (let x = 0; x < stride; x++) {
    const u = (x + .5) / stride, v = (y + .5) / stride;
    const a = source(bounds[0] + u * bounds[2], bounds[1] + v * bounds[3]);
    const b = base(target[0] + u * target[2], target[1] + v * target[3]);
    if (a[3] >= 128 || b[3] >= 128) union++;
    if (a[3] < 128 || b[3] < 128) continue;
    shared++;
    for (let c = 0; c < 3; c++) error += Math.abs(a[c] - b[c]);
  }
  const maskIoU = union ? shared / union : 0;
  const rgb = shared ? error / (shared * 3) : 255;
  return { maskIoU, rgb, score: rgb + 100 * (1 - maskIoU) };
}

function fit(source, seed, target, stayInside = false) {
  let best = seed;
  for (const step of [.04, .02, .01]) {
    const center = best;
    let score = Infinity;
    for (const dx of [-2, -1, 0, 1, 2]) for (const dy of [-2, -1, 0, 1, 2]) {
      for (const dw of [-1, 0, 1]) for (const dh of [-1, 0, 1]) {
        const bounds = center.map((value, i) => value + step * [dx, dy, dw, dh][i]);
        if (bounds[2] <= 0 || bounds[3] <= 0) continue;
        if (stayInside && (bounds[0] < 0 || bounds[1] < 0 ||
          bounds[0] + bounds[2] > 1 || bounds[1] + bounds[3] > 1)) continue;
        const result = evaluate(source, bounds, target, 24);
        if (result.score < score) {
          best = bounds;
          score = result.score;
        }
      }
    }
  }
  return { bounds: best, ...evaluate(source, best, target, 64) };
}

const report = [];
const inputs = [
  ['left', leftPath, 0, .52, 883], ['right', rightPath, .48, .52, 1092],
];
if (stripPath) inputs.push(['right-strip', stripPath, .75, .25, null]);
for (const [column, path] of otherStrips.entries()) {
  if (column > 2) throw Error('只支持另外三个窄带');
  inputs.push(['strip-' + column, path, column / 4, .25, null]);
}
for (const [index, path] of seams.entries()) {
  if (index > 2) throw Error('只支持三个根颈接缝');
  inputs.push(['seam-' + (index + 1), path, (index + 1) / 4 - .125, .25, null]);
}
for (const [id, file, start, span, usefulWidth] of inputs) {
  const bytes = readFileSync(file);
  const image = PNG.sync.read(bytes);
  let begin = 0, end = usefulWidth ?? image.width;
  if (usefulWidth == null) {
    const opaqueColumns = new Uint32Array(image.width);
    for (let y = 0; y < image.height; y++) for (let x = 0; x < image.width; x++) {
      if (image.data[(y * image.width + x) * 4 + 3] >= 128) opaqueColumns[x]++;
    }
    begin = opaqueColumns.findIndex(count => count > image.height / 10);
    end = opaqueColumns.findLastIndex(count => count > image.height / 10) + 1;
    if (begin < 0) throw Error('右侧根颈候选缺少有效透明图像');
  }
  const offset = begin / image.width;
  const width = (end - begin) / image.width;
  const source = grid(image);
  const target = [start, 0, span, 1];
  const full = fit(source, [offset, 0, width, 1], target, usefulWidth == null);
  const patches = [];
  const strip = usefulWidth == null;
  const patchWidth = strip ? 1 : .56;
  for (const y of [0, .29, .58]) for (const x of strip ? [0] : [0, .44]) {
    const local = [start + x * span, y, patchWidth * span, .42];
    const result = fit(source, [offset + x * width, y, patchWidth * width, .42], local, strip);
    const [u, v, w, h] = result.bounds;
    const native = [
      Math.floor((Math.min(1, u + w) - Math.max(0, u)) * image.width),
      Math.floor((Math.min(1, v + h) - Math.max(0, v)) * image.height),
    ];
    const required = collar.rect.slice(2).map((size, axis) =>
      Math.ceil(size * local[axis + 2] * 5400 / layout.canvas[axis]));
    patches.push({ target: local, ...result, native, required });
  }
  report.push({ id, file, size: [image.width, image.height], sha256: createHash('sha256').update(bytes).digest('hex'),
    original: evaluate(source, [offset, 0, width, 1], target, 64), full, patches });
}
console.log(JSON.stringify(report, null, 2));
