import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fidelityHash } from './stage-fidelity-candidate.mjs';

const qa = resolve('build/qa/fidelity-execution-baseline');
const source = resolve('assets/source/magic_tree/fidelity_v1');
const args = process.argv.slice(2);
const fourPlaques = args.includes('--four-plaques');
const localSupports = args.includes('--middle-wood-supports');
const destination = resolve(args.find(arg => !arg.startsWith('--'))
  ?? 'build/tree-fidelity-age-preview/assets');
const registry = JSON.parse(readFileSync(resolve(source, 'manifest.json'), 'utf8'));
const middle = JSON.parse(readFileSync(resolve(qa, 'middle-rear-canopy-detail/detail.json'), 'utf8'));
const matureDir = resolve(qa, 'static-art-candidate-master-material-hole-linear');
const mature = JSON.parse(readFileSync(resolve(matureDir, 'tree_art.json'), 'utf8'));

const [canvasWidth] = mature.canvas;
const master = registry.sources.find(record => record.sha256 === mature.masterSha256);
const ground = master.alpha.boundsAtAlpha8[3];
const middleFrameOutlines = {
  'chapter-b': 'M0,0 H1086 V940 C1034,963 989,997 961,1043 C936,1087 937,1118 952,1146 C967,1170 963,1190 945,1205 C922,1231 891,1247 867,1280 L800,1448 H0 Z',
  'section-b': mature.patches.find(patch => patch.id === 'section-a').frameClip.outline,
};

function middleWoodSupport(patch, root, tip, scale) {
  const side = Math.sign(tip[0] - root[0]);
  const length = Math.hypot(tip[0] - root[0], tip[1] - root[1]);
  const sections = [
    [-.22, 1], [0, 8], [.24, 12], [.55, 10], [.83, 7], [1.15, 5],
  ];
  const restXY = [];
  const uvXY = [];
  const indices = [];
  for (const [index, [t, radius]] of sections.entries()) {
    const center = root.map((start, axis) => start + (tip[axis] - start) * t);
    center[1] += Math.sin(Math.PI * t) * 5 * scale;
    restXY.push(center[0], center[1] - radius * scale, center[0], center[1] + radius * scale);
    const u = side < 0 ? 537 : 603;
    const v = (side < 0 ? 914 : 876) - t * length / scale;
    uvXY.push(u - radius * side / 2, v, u + radius * side / 2, v);
    if (index > 0) {
      const a = (index - 1) * 2;
      indices.push(a, a + 2, a + 3, a, a + 3, a + 1);
    }
  }
  return { ...patch, pageId: 'age-base', restXY, uvXY, indices };
}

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
    id: 'age-tree', pageId: 'age-base', order: 0, parentPortId: null,
    restXY: corners([left, top, right, bottom]).map(project),
    uvXY: corners([left, top, right, bottom]), indices: [0,1,2,0,2,3],
  }];
  const plaques = [];
  const ports = [];
  for (const [id, anchor] of anchors) {
    const plaque = mature.plaques.find(item => item.id === id);
    const support = mature.patches.find(item => item.id === plaque.supportPatchId);
    const mother = support?.supportAxis.slice(0, 2) ?? plaque.framePort;
    const shift = anchor.map((value, axis) => value - mother[axis]);
    const move = (value, axis) => project(value + shift[axis % 2], axis);
    const x = (anchor[0] - left) / (right - left);
    const y = (anchor[1] - top) / (bottom - top);
    const maturePort = mature.ports.find(port => port.id === plaque.supportPortId);
    ports.push({
      id: plaque.supportPortId, patchId: 'age-tree', widthPx: maturePort.widthPx * scale,
      triangle: x >= y ? 0 : 1,
      barycentric: x >= y ? [1 - x, x - y, y] : [1 - y, x, y - x],
    });
    for (const patchId of [plaque.supportPatchId, plaque.paperPatchId, plaque.framePatchId].filter(Boolean)) {
      const patch = mature.patches.find(item => item.id === patchId);
      if (patch === support && localSupports) {
        const mesh = middleWoodSupport(patch, anchor.map(project), plaque.framePort.map(move), scale);
        patches.push({ ...mesh, order: patches.length, supportAxis: patch.supportAxis.map(move) });
        continue;
      }
      const page = mature.pages.find(item => item.id === patch.pageId);
      copy(page, resolve(matureDir, page.path));
      patches.push({
        ...patch,
        order: patches.length,
        restXY: patch.restXY.map(move),
        ...(patch.supportAxis ? { supportAxis: patch.supportAxis.map(move) } : {}),
        ...(patch.frameClip ? {
          frameClip: {
            ...patch.frameClip,
            outline: (localSupports && middleFrameOutlines[patchId]) || patch.frameClip.outline,
            origin: patch.frameClip.origin.map(move),
            scale: patch.frameClip.scale * scale,
          },
        } : {}),
      });
    }
    plaques.push({ ...plaque, framePort: plaque.framePort.map(move) });
  }
  for (const page of details) copy(page, resolve(qa, 'middle-rear-canopy-detail', page.path));
  const manifest = {
    schemaVersion: 1, canvas: mature.canvas, masterSha256: entry.sha256,
    ages: mature.ages, pages, patches, plaques, ports,
    readingDetail: details.map(({id, covered, rect: [x, y, width, height]}) => ({
      id, covered, rect: [project(x, 0), project(y, 1), width * scale, height * scale],
    })),
  };
  writeFileSync(resolve(dir, 'tree_art.json'), JSON.stringify(manifest, null, 2) + '\n');
  console.log(age + '：' + pages.length + ' 张纹理页');
}

const seed = registry.sources.find(entry => entry.id === 'seedling-short-root-candidate-v1');
buildAge('seedling', seed, 810);
const entry = registry.sources.find(record => record.path === middle.source[1].path);
const anchors = [['chapter-a', [402, 626]], ['section-a', [920, 640]]];
if (fourPlaques || localSupports) anchors.push(['chapter-b', [524, 868]], ['section-b', [602, 850]]);
buildAge('middle', entry, 940, middle.pages, anchors);
