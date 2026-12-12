import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { join } from 'node:path';
import assert from 'node:assert/strict';
import { PNG } from 'pngjs';

const project = process.argv[2] ?? 'build/qa/fidelity-execution-baseline/mobile-component-review-short-landscape/project';
const root = 'assets/source/magic_tree/fidelity_v1';
const layout = JSON.parse(readFileSync(join(root, 'art_layout.json')));
const { labels, ages } = layout.staticAgeLandmarks;
const seed = ages.find(item => item.id === 'seedling');
// 左外枝、两条前根按本次母稿可见木体布点。右枝采用现有肩枝与上枝假设，成熟低右枝须另行出生。
const inputs = [
  ['seedling', seed.source, seed.points, [[426,678],[334,627],[310,619]], [[518,1220],[484,1260]], [[557,1225],[589,1255]]],
  ['middle', 'raw/middle-reference-bridge-v1.png',
    [[525,1170],[467,835],[346,749],[526,707],[477,1279],[589,1278]],
    [[407,775],[378,760]], [[509,1215],[492,1252]], [[547,1231],[570,1260]]],
  ['candidate', 'raw/mature-reference-cutout-v1.png',
    [[485,1010],[420,817],[266,735],[551,706],[353,1193],[601,1194]],
    [[363,751],[312,728]], [[437,1090],[405,1150]], [[552,1086],[578,1143]]],
];
const report = inputs.map(([dir, source, points, left, rootL, rootR]) => {
  const art = JSON.parse(readFileSync(join(project, 'tree_fidelity_' + dir, 'tree_art.json')));
  const bytes = readFileSync(join(root, source));
  const sha256 = createHash('sha256').update(bytes).digest('hex');
  assert.equal(sha256, art.masterSha256);
  const image = PNG.sync.read(bytes);
  function sample([x, y]) {
    assert.ok(x >= 1 && x < image.width - 1 && y >= 1 && y < image.height - 1);
    let min = 255;
    for (let v = y - 1; v <= y + 1; v++) for (let u = x - 1; u <= x + 1; u++) {
      min = Math.min(min, image.data[(v * image.width + u) * 4 + 3]);
    }
    assert.ok(min >= 224, source + ' 疑似脱离实体 ' + [x, y] + ' alpha=' + min);
    return min;
  }
  function trace(path) {
    assert.ok(path.length > 1, source + ' 未找到右枝观察点');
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
  const right = layout.currentRightBranchStudy.axes.find(a => source === 'raw/' + a.sourceId + '.png' &&
    a.branch !== 'right-lower');
  if (dir !== 'seedling') assert.ok(right, source + ' 未登记右枝');
  const paths = {
    left: trace([points[1], ...left, points[2]]),
    rootL: trace([points[0], ...rootL, points[4]]),
    rootR: trace([points[0], ...rootR, points[5]]),
    right: trace(right ? right.points.slice(right.points.findIndex(([x, y]) => x === points[3][0] && y === points[3][1])) : [points[3], [669,619], [710,606]]),
  };
  return { source, sha256, measurements: points.map((xy, i) => ({ label: labels[i], xy, min: sample(xy) })), paths };
});
mkdirSync('build/qa/current-assets', {recursive:true});
writeFileSync('build/qa/current-assets/landmarks.json', JSON.stringify(report, null, 2));
console.log(report.map(item => ({source: item.source, points: item.measurements.map(p => p.min),
  axes: Object.values(item.paths).map(p => p.min)})));
