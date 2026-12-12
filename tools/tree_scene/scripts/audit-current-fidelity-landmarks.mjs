import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { join } from 'node:path';
import assert from 'node:assert/strict';
import { PNG } from 'pngjs';

const project = process.argv[2] ?? 'build/qa/fidelity-execution-baseline/mobile-component-review-short-landscape/project';
const root = 'assets/source/magic_tree/fidelity_v1';
const { labels, ages } = JSON.parse(readFileSync(join(root, 'current_age_ports.json')));
assert.deepEqual(ages.map(item => item.id), ['seedling', 'middle', 'mature']);
assert.equal(labels.length, 6);
const {sha256: layoutSha, ...address} = JSON.parse(readFileSync(join(root, 'art_layout.json'))).matureChapterAddress;
assert.equal(address.masterSha256, ages[2].sha256);
assert.equal(createHash('sha256').update(JSON.stringify(address)).digest('hex'), layoutSha);
const report = ages.map(({ id, source, sha256: expected, points, paths: axes }) => {
  const dir = id === 'mature' ? 'candidate' : id;
  assert.equal(points.length, labels.length);
  const art = JSON.parse(readFileSync(join(project, 'tree_fidelity_' + dir, 'tree_art.json')));
  const bytes = readFileSync(join(root, source));
  const sha256 = createHash('sha256').update(bytes).digest('hex');
  assert.equal(sha256, expected);
  assert.equal(sha256, art.masterSha256);
  const image = PNG.sync.read(bytes);
  function sample([x, y]) {
    assert.ok(Number.isInteger(x) && Number.isInteger(y));
    assert.ok(x >= 1 && x < image.width - 1 && y >= 1 && y < image.height - 1);
    let min = 255;
    for (let v = y - 1; v <= y + 1; v++) for (let u = x - 1; u <= x + 1; u++) {
      min = Math.min(min, image.data[(v * image.width + u) * 4 + 3]);
    }
    assert.ok(min >= 224, source + ' 疑似脱离实体 ' + [x, y] + ' alpha=' + min);
    return min;
  }
  function trace(path, start, end) {
    assert.ok(path.length > 1 && path.every(xy => xy.length === 2 && xy.every(Number.isInteger)));
    assert.deepEqual(path[0], points[start]);
    if (end != null) assert.deepEqual(path.at(-1), points[end]);
    let min = 255, samples = 0;
    for (let i = 1; i < path.length; i++) {
      const [x, y] = path[i - 1], [u, v] = path[i];
      const n = Math.ceil(Math.hypot(u - x, v - y) * 2);
      for (let k = 0; k <= n; k++) {
        min = Math.min(min, sample([Math.round(x + (u - x) * k / n), Math.round(y + (v - y) * k / n)]));
        samples++;
      }
    }
    return { path, samples, min };
  }
  const paths = {
    left: trace(axes.left, 1, 2),
    rootL: trace(axes.rootL, 0, 4),
    rootR: trace(axes.rootR, 0, 5),
    right: trace(axes.right, 3),
  };
  return { source, sha256, measurements: points.map((xy, i) => ({ label: labels[i], xy, min: sample(xy) })), paths };
});
mkdirSync('build/qa/current-assets', {recursive:true});
writeFileSync('build/qa/current-assets/landmarks.json', JSON.stringify(report, null, 2));
console.log(report.map(item => ({source: item.source, points: item.measurements.map(p => p.min),
  axes: Object.values(item.paths).map(p => p.min)})));
