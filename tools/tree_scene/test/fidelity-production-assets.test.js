import test from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';

const root = new URL('../../../assets/tree_scene/fidelity/', import.meta.url);
const source = new URL('../../source/magic_tree/fidelity_v1/', root);
const read = (file, base = root) => readFileSync(new URL(file, base));
const json = (file, base) => JSON.parse(read(file, base));
const sha = file => createHash('sha256').update(read(file)).digest('hex');

test('正式阅读清单包含四区冠层，图页逐项核对且不混入复验素材', () => {
  const { pages, sourceLayers } = json('tree_soil.json');
  assert.equal(sourceLayers.pageId, 'master');
  assert.equal(pages.length, 25);
  for (const id of ['east-canopy', 'west-canopy', 'mid-canopy', 'top-canopy']) {
    assert.ok(pages.some(page => page.id === id), id);
  }
  for (const page of pages) assert.equal(sha(page.path), page.sha256, page.path);
  assert.deepEqual(readdirSync(root).sort(), [
    ...pages.map(page => page.path),
    'tree_soil.json', 'art_layout.json', 'plaque-support-sheet-v1.png',
    'current_age_ports.json', 'sapling_sections.json', 'late_sections.json',
    'seed.png', 'middle.png', 'branch.png', 'canopy.png', 'canopy.json', 'bare.png',
  ].sort());
});

test('三龄图、冠层与挂点共用批准母稿', () => {
  for (const file of ['art_layout.json', 'current_age_ports.json', 'sapling_sections.json', 'late_sections.json']) {
    assert.deepEqual(json(file), json(file, source), file);
  }
  const { ages } = json('current_age_ports.json');
  for (const [i, name] of ['seed.png', 'middle.png', 'master.png'].entries()) {
    assert.equal(sha(name), ages[i].sha256, name);
  }
  assert.equal(json('tree_soil.json').masterSha256, ages[2].sha256);
  assert.equal(json('canopy.json').masterSha256, ages[2].sha256);
  assert.equal(json('art_layout.json').matureReferenceVisibleLayers.masterSha256, ages[2].sha256);
  for (const [name, original] of [
    ['branch.png', 'young-low-right-bough-v1.png'],
    ['bare.png', 'mature-bare-candidate-v1.png'],
    ['plaque-support-sheet-v1.png', 'plaque-support-sheet-v1.png'],
  ]) {
    assert.ok(read(name).equals(read('raw/' + original, source)), name);
  }
  assert.equal(sha('canopy.png'), 'bb3b650097dd4d5dc9614e43004a28b6ba9efdde994325dcda5ec722cb53474d');
});
