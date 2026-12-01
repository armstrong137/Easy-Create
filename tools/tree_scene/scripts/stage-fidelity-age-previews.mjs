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

const [canvasWidth] = mature.canvas;
const master = registry.sources.find(record => record.sha256 === mature.masterSha256);
const ground = master.alpha.boundsAtAlpha8[3];

function buildAge(age, entry, visibleHeight, details = [], anchors = []) {
  const dir = resolve(destination, 'tree_fidelity_' + age);
  mkdirSync(dir, { recursive: true });
  const [left, top, right, bottom] = entry.alpha.boundsAtAlpha8;
  const scale = visibleHeight / (bottom - top);
  const origin = [canvasWidth / 2 - (left + right) * scale / 2, ground - bottom * scale];
  const project = (value, axis) => value * scale + origin[axis % 2];
  const pages = [];
  function copy(record, original) {
    if (pages.some(page => page.id === record.id)) return;
    const path = record.id + '.png';
    if (fidelityHash(readFileSync(original)) !== record.sha256) throw Error('资源哈希不符：' + original);
    copyFileSync(original, resolve(dir, path));
    pages.push({ id: record.id, path, width: record.width, height: record.height, sha256: record.sha256 });
  }
  copy({ ...entry, id: 'age-base' }, resolve(source, entry.path));
  const corners = ([l,t,r,b]) => [l,t,r,t,r,b,l,b];
  const patches = [{
    id: 'age-tree', pageId: 'age-base', order: 0,
    restXY: corners([left, top, right, bottom]).map(project),
    uvXY: corners([left, top, right, bottom]), indices: [0,1,2,0,2,3],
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
        restXY: patch.restXY.map((value, axis) => project(value + shift[axis % 2], axis)),
        ...(patch.frameClip ? {
          frameClip: {
            ...patch.frameClip,
            origin: patch.frameClip.origin.map((value, axis) => project(value + shift[axis], axis)),
            scale: patch.frameClip.scale * scale,
          },
        } : {}),
      });
    }
    plaques.push({ ...plaque, framePort: anchor.map(project) });
  }
  for (const page of details) copy(page, resolve(qa, 'middle-rear-canopy-detail', page.path));
  const manifest = {
    schemaVersion: 1, canvas: mature.canvas, masterSha256: entry.sha256,
    pages, patches, plaques, ports: [],
    readingDetail: details.map(({id, rect: [x, y, width, height]}) => ({
      id, rect: [project(x, 0), project(y, 1), width * scale, height * scale],
    })),
  };
  writeFileSync(resolve(dir, 'tree_art.json'), JSON.stringify(manifest, null, 2) + '\n');
  console.log(age + '：' + pages.length + ' 张纹理页');
}

const seed = registry.sources.find(entry => entry.id === 'seedling-short-root-candidate-v1');
buildAge('seedling', seed, 810);
const entry = registry.sources.find(record => record.path === middle.source[1].path);
buildAge('middle', entry, 940, middle.pages, [['chapter-a', [402, 626]], ['section-a', [920, 640]]]);
