import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fidelityHash } from './stage-fidelity-candidate.mjs';

const qa = resolve('build/qa/fidelity-execution-baseline');
const source = resolve('assets/source/magic_tree/fidelity_v1');
const destination = resolve(process.argv[2] ?? 'build/tree-fidelity-age-preview/assets');
const registry = JSON.parse(readFileSync(resolve(source, 'manifest.json'), 'utf8'));
const middle = JSON.parse(readFileSync(resolve(qa, 'middle-rear-canopy-detail/detail.json'), 'utf8'));
const matureDir = resolve(qa, 'static-art-candidate-master-material-hole-linear');
const mature = JSON.parse(readFileSync(resolve(matureDir, 'tree_art.json'), 'utf8'));

function buildAge(age, sourcePath, scene, details = [], anchors = []) {
  const dir = resolve(destination, 'tree_fidelity_' + age);
  mkdirSync(dir, { recursive: true });
  const entry = registry.sources.find(record => record.path === sourcePath);
  const pages = [];
  function copy(record, original) {
    if (pages.some(page => page.id === record.id)) return;
    const path = record.id + '.png';
    if (fidelityHash(readFileSync(original)) !== record.sha256) throw Error('资源哈希不符：' + original);
    copyFileSync(original, resolve(dir, path));
    pages.push({ id: record.id, path, width: record.width, height: record.height, sha256: record.sha256 });
  }
  copy({ ...entry, id: 'age-base' }, resolve(source, sourcePath));
  const corners = ([l,t,r,b]) => [l,t,r,t,r,b,l,b];
  const patches = [{
    id: 'age-tree', pageId: 'age-base', order: 0,
    restXY: corners(scene.rect), uvXY: corners(scene.uv), indices: [0,1,2,0,2,3],
  }];
  const plaques = [];
  for (const [id, anchor] of anchors) {
    const plaque = mature.plaques.find(item => item.id === id);
    const shift = anchor.map((value, axis) => value - plaque.framePort[axis]);
    for (const patchId of [plaque.paperPatchId, plaque.framePatchId]) {
      const patch = mature.patches.find(item => item.id === patchId);
      const page = mature.pages.find(item => item.id === patch.pageId);
      copy(page, resolve(matureDir, page.path));
      patches.push({
        ...patch,
        order: patches.length,
        restXY: patch.restXY.map((value, axis) => value + shift[axis % 2]),
        ...(patch.frameClip ? {
          frameClip: {
            ...patch.frameClip,
            origin: patch.frameClip.origin.map((value, axis) => value + shift[axis]),
          },
        } : {}),
      });
    }
    plaques.push({ ...plaque, framePort: anchor });
  }
  for (const page of details) copy(page, resolve(qa, 'middle-rear-canopy-detail', page.path));
  const manifest = {
    schemaVersion: 1, canvas: scene.canvas, masterSha256: entry.sha256,
    pages, patches, plaques, ports: [],
    readingDetail: details.map(({id, rect}) => ({id, rect})),
  };
  writeFileSync(resolve(dir, 'tree_art.json'), JSON.stringify(manifest, null, 2) + '\n');
  console.log(age + '：' + pages.length + ' 张纹理页');
}

const seed = registry.sources.find(entry => entry.id === 'seedling-short-root-candidate-v1');
const [left, top, right, bottom] = seed.alpha.boundsAtAlpha8;
const seedWidth = (right - left) * 540 / (bottom - top);
buildAge('seedling', seed.path, {
  canvas: [1254, 1254], uv: [left, top, right, bottom],
  rect: [627 - seedWidth / 2, 640, 627 + seedWidth / 2, 1180],
});
const entry = registry.sources.find(record => record.path === middle.source[1].path);
const middleRect = [0, 0, entry.width, entry.height];
buildAge('middle', entry.path, {
  canvas: [entry.width, entry.height], uv: middleRect, rect: middleRect,
}, middle.pages, [['chapter-a', [402, 626]], ['section-a', [920, 640]]]);
