import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { PNG } from 'pngjs';

const [leftPath, rightPath] = process.argv.slice(2);
if (!leftPath || !rightPath) throw Error('请传入左右根颈补绘 PNG');
const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const collar = layout.detailSourceDraft.regions.find(region => region.id === 'root-collar');
const reference = PNG.sync.read(readFileSync(new URL(collar.source, root)));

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

function fit(source, seed, target) {
  let best = seed;
  for (const step of [.04, .02, .01]) {
    const center = best;
    let score = Infinity;
    for (const dx of [-2, -1, 0, 1, 2]) for (const dy of [-2, -1, 0, 1, 2]) {
      for (const dw of [-1, 0, 1]) for (const dh of [-1, 0, 1]) {
        const bounds = center.map((value, i) => value + step * [dx, dy, dw, dh][i]);
        if (bounds[2] <= 0 || bounds[3] <= 0) continue;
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
for (const [id, file, start, usefulWidth] of [
  ['left', leftPath, 0, 883], ['right', rightPath, .48, 1092],
]) {
  const bytes = readFileSync(file);
  const image = PNG.sync.read(bytes);
  const width = usefulWidth / image.width;
  const source = grid(image);
  const target = [start, 0, .52, 1];
  const full = fit(source, [0, 0, width, 1], target);
  const patches = [];
  for (const y of [0, .29, .58]) for (const x of [0, .44]) {
    const local = [start + x * .52, y, .56 * .52, .42];
    const result = fit(source, [x * width, y, .56 * width, .42], local);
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
    original: evaluate(source, [0, 0, width, 1], target, 64), full, patches });
}
console.log(JSON.stringify(report, null, 2));
