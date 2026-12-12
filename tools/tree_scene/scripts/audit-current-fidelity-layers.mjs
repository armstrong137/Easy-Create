import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { PNG } from 'pngjs';
import { auditFidelityArt } from './audit-fidelity-art.mjs';

// 复验包只携带分层图，母稿按清单哈希回查仓库。只审原位可见像素，不含阅读补绘。
const project = process.argv[2] ?? 'build/qa/fidelity-execution-baseline/mobile-component-review-short-landscape/project';
const report = [];
for (const [age, source] of [
  ['seedling', 'seedling-short-root-candidate-v1'],
  ['middle', 'middle-reference-bridge-v1'],
  ['candidate', 'mature-reference-cutout-v1'],
]) {
  const dir = join(project, 'tree_fidelity_' + age);
  const input = join(dir, 'tree_art.json');
  const masterPath = 'assets/source/magic_tree/fidelity_v1/raw/' + source + '.png';
  const stats = auditFidelityArt(input, { masterPath });
  const art = JSON.parse(readFileSync(input));
  const master = PNG.sync.read(readFileSync(masterPath));
  const seen = new Uint8Array(master.width * master.height);
  const layers = art.sourceLayers;
  let visible = 0, duplicate = 0, changed = 0, missing = 0, croppedTrace = 0, croppedMaxAlpha = 0;
  assert.equal(stats.plaques, age === 'seedling' ? 0 : 4);
  if (age !== 'seedling') {
    assert.deepEqual(art.canvas, [master.width, master.height]);
    assert.equal(new Set(layers.layers).size, 4);
    for (const id of layers.layers) {
      const [x, y] = layers.offsets[id];
      const page = PNG.sync.read(readFileSync(join(dir, art.pages.find(p => p.id === id).path)));
      assert.ok(Number.isInteger(x) && Number.isInteger(y) && x >= 0 && y >= 0 &&
        x + page.width <= master.width && y + page.height <= master.height, id);
      for (let i = 0; i < page.width * page.height; i++) {
        if (!page.data[4 * i + 3]) continue;
        const j = (y + Math.floor(i / page.width)) * master.width + x + i % page.width;
        if (seen[j]++) duplicate++;
        if (page.data.readUInt32LE(i * 4) !== master.data.readUInt32LE(j * 4)) changed++;
      }
    }
  } else {
    const [patch] = art.patches;
    const [x, y, right, , , bottom] = patch.uvXY;
    assert.deepEqual(patch.uvXY, [x, y, right, y, right, bottom, x, bottom]);
    assert.deepEqual(patch.indices, [0, 1, 2, 0, 2, 3]);
    assert.ok(patch.uvXY.every(Number.isInteger) && x >= 0 && y >= 0 &&
      right <= master.width && bottom <= master.height && x < right && y < bottom);
    assert.equal(art.pages[0].sha256, art.masterSha256);
    for (let row = y; row < bottom; row++) seen.fill(1, row * master.width + x, row * master.width + right);
  }
  for (let i = 0; i < seen.length; i++) {
    if (!master.data[4 * i + 3]) continue;
    visible++;
    if (seen[i]) continue;
    // 幼苗按设计裁区上图。沿用开孔审计的 alpha < 8 判据，单列裁区外的微弱残留。
    const alpha = master.data[4 * i + 3];
    if (age === 'seedling' && alpha < 8) {
      croppedTrace++;
      croppedMaxAlpha = Math.max(croppedMaxAlpha, alpha);
    } else missing++;
  }
  report.push({age, source, ...stats, visible, croppedTrace, croppedMaxAlpha, missing, duplicate, changed});
  if (missing || duplicate || changed) process.exitCode = 1;
}
console.log(JSON.stringify(report, null, 2));
