import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { ShapeUtils, Vector2 } from 'three';
import { fidelityHash } from './stage-fidelity-candidate.mjs';

const qa = resolve('build/qa/fidelity-execution-baseline');
const source = resolve('assets/source/magic_tree/fidelity_v1');
const args = process.argv.slice(2);
const fourPlaques = args.includes('--four-plaques');
const localSupports = args.includes('--middle-wood-supports');
const neutralFrames = args.includes('--middle-neutral-frames');
const recessTips = neutralFrames || args.includes('--middle-recessed-frames');
const cleanFrames = recessTips || args.includes('--middle-clean-frames');
const middleLayers = args.includes('--middle-visible-layers');
const middleDetailDir = resolve(qa, args.includes('--middle-root-detail')
  ? 'middle-rear-canopy-root-detail' : 'middle-rear-canopy-detail');
const destination = resolve(args.find(arg => !arg.startsWith('--'))
  ?? 'build/tree-fidelity-age-preview/assets');
const registry = JSON.parse(readFileSync(resolve(source, 'manifest.json'), 'utf8'));
const middle = JSON.parse(readFileSync(resolve(middleDetailDir, 'detail.json'), 'utf8'));
const matureDir = resolve(qa, 'static-art-candidate-master-material-hole-linear');
const mature = JSON.parse(readFileSync(resolve(matureDir, 'tree_art.json'), 'utf8'));

const [canvasWidth] = mature.canvas;
const master = registry.sources.find(record => record.sha256 === mature.masterSha256);
const ground = master.alpha.boundsAtAlpha8[3];
const middleFrameOutlines = {
  'chapter-b': 'M0,0 H1086 V940 C1034,963 989,997 961,1043 C936,1087 937,1118 952,1146 C967,1170 963,1190 945,1205 C922,1231 891,1247 867,1280 L800,1448 H0 Z',
  'section-b': mature.patches.find(patch => patch.id === 'section-a').frameClip.outline,
};

function recessedTip(bytes, chapter) {
  const image = PNG.sync.read(bytes);
  // 框轮廓和纸窗远离这个范围，只让伸入母枝的圆端露出底下同坐标树皮。
  const [left, top, right, bottom] = chapter ? [990, 974, 1086, 1109] : [0, 1010, 94, 1145];
  for (let y = top; y < bottom; y++) {
    for (let x = left; x < right; x++) {
      const t = Math.min(1, (chapter ? x - left : right - 1 - x) / 70);
      const index = (y * image.width + x) * 4 + 3;
      image.data[index] = Math.round(image.data[index] * (1 - t * t * (3 - 2 * t)));
    }
  }
  if (neutralFrames) {
    // 以中龄树皮的色差约束暖色，保持源纹理亮度和高光位置。
    for (let i = 0; i < image.data.length; i += 4) {
      if (!image.data[i + 3]) continue;
      const luminance = .2126 * image.data[i] + .7152 * image.data[i + 1] + .0722 * image.data[i + 2];
      for (let c = 0; c < 3; c++) {
        image.data[i + c] = Math.round(luminance + .72 * (image.data[i + c] - luminance));
      }
    }
  }
  return PNG.sync.write(image);
}

function cleanFrameGeometry(record, file, scenePort, sourcePort, windowBounds) {
  const {width, height, data} = PNG.sync.read(readFileSync(file));
  const [left, top, right, bottom] = windowBounds;
  const cx = Math.floor((left + right) / 2);
  const cy = Math.floor((top + bottom) / 2);
  const colors = (x, y) => data[(y * width + x) * 4 + 3];
  const outer = [[0, 0], [width, 0], [width, height], [0, height]];
  const rows = Array.from({length: 65}, (_, i) => Math.round(top + 8 + i * (bottom - top - 16) / 64));
  rows.push(cy);
  rows.sort((a, b) => a - b);
  const leftSide = [], rightSide = [];
  for (const y of new Set(rows)) {
    let l = cx, r = cx;
    while (l > 0 && colors(l, y) < 8) l--;
    while (r < width - 1 && colors(r, y) < 8) r++;
    if (l === 0 || r === width - 1 || r - l < 4) throw Error(record.id + ' 纸窗行未被实体木框包围');
    leftSide.push([l + 2, y]);
    rightSide.push([r - 2, y]);
  }
  const hole = [...leftSide, ...rightSide.reverse()];
  const framePoints = [...outer, ...hole];
  const vectors = points => points.map(([x, y]) => new Vector2(x, y));
  const nonzero = (points, [a, b, c]) => {
    const [[x, y], [u, v], [s, t]] = [points[a], points[b], points[c]];
    return (u - x) * (t - y) !== (v - y) * (s - x);
  };
  const triangles = ShapeUtils.triangulateShape(vectors(outer), [vectors(hole)])
    .filter(triangle => nonzero(framePoints, triangle));
  const bindings = [leftSide.find(point => point[1] === cy), hole[0],
    rightSide.find(point => point[1] === cy), leftSide.at(-1)].map(point => {
    const vertex = outer.length + hole.indexOf(point);
    const triangle = triangles.findIndex(indices => indices.includes(vertex));
    return {triangle, barycentric: triangles[triangle].map(index => Number(index === vertex))};
  });
  const scale = .142;
  const place = point => point.map((value, axis) => scenePort[axis] + (value - sourcePort[axis]) * scale);
  // 纸沿深入框内，透明边在框下叠合，纸窗中央没有木纹三角。
  const paper = hole.map(([x, y]) => [cx + (x - cx) * 1.045, cy + (y - cy) * 1.045]);
  return {
    bindings,
    frame: {restXY: framePoints.flatMap(place),
      uvXY: framePoints.flat(), indices: triangles.flat()},
    paper: {restXY: paper.flatMap(place), uvXY: paper.flatMap(([x,y]) => [x / width, y / height]),
      indices: ShapeUtils.triangulateShape(vectors(hole), [])
        .filter(triangle => nonzero(hole, triangle)).flat()},
  };
}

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
  let sourceLayers;
  const sourceOffsets = {};
  if (age === 'middle' && middleLayers) {
    const layersDir = resolve(qa, 'visible-layers-middle');
    const report = JSON.parse(readFileSync(resolve(layersDir, 'report.json'), 'utf8'));
    if (report.masterSha256 !== entry.sha256 || report.rgbaChanged !== 0) {
      throw Error('中龄分层与当前母稿不一致');
    }
    sourceLayers = ['rear', 'shared', 'middle', 'front'].map(role => {
      const layer = report.regions.find(region => region.layer === role);
      const path = layer.id + '.png';
      const original = readFileSync(resolve(layersDir, path));
      if (fidelityHash(original) !== layer.assetSha256) throw Error('中龄分区哈希不符：' + path);
      const image = PNG.sync.read(original);
      let left = image.width, top = image.height, right = 0, bottom = 0;
      for (let y = 0; y < image.height; y++) for (let x = 0; x < image.width; x++) {
        if (!image.data.readUInt32LE((y * image.width + x) * 4)) continue;
        left = Math.min(left, x);
        top = Math.min(top, y);
        right = Math.max(right, x + 1);
        bottom = Math.max(bottom, y + 1);
      }
      const cropped = new PNG({ width: right - left, height: bottom - top });
      PNG.bitblt(image, cropped, left, top, cropped.width, cropped.height, 0, 0);
      const bytes = PNG.sync.write(cropped);
      writeFileSync(resolve(dir, path), bytes);
      pages.push({ id: layer.id, path, width: cropped.width, height: cropped.height, sha256: fidelityHash(bytes) });
      sourceOffsets[layer.id] = [left, top];
      return layer.id;
    });
  }
  const corners = ([l,t,r,b]) => [l,t,r,t,r,b,l,b];
  const uvXY = corners(age === 'seedling'
    ? [0, 0, entry.width, entry.height]
    : [left, top, right, bottom]);
  const patches = [{
    id: 'age-tree', pageId: 'age-base', order: 0, parentPortId: null,
    restXY: uvXY.map(project),
    uvXY, indices: [0,1,2,0,2,3],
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
    if (cleanFrames && support) {
      const part = id.split('-')[0];
      const chapter = part === 'chapter';
      const frameRecord = registry.sources.find(item => item.id === 'middle-' + part + '-clean-frame-source-v1');
      const file = resolve(source, frameRecord.path);
      if (recessTips) {
        const original = readFileSync(file);
        if (fidelityHash(original) !== frameRecord.sha256) throw Error('资源哈希不符：' + file);
        const bytes = recessedTip(original, chapter);
        const path = frameRecord.id + (neutralFrames ? '-neutral.png' : '-recessed.png');
        writeFileSync(resolve(dir, path), bytes);
        pages.push({id: frameRecord.id, path, width: frameRecord.width, height: frameRecord.height,
          sha256: fidelityHash(bytes)});
      } else {
        copy(frameRecord, file);
      }
      const scenePort = anchor.map(project);
      const mesh = cleanFrameGeometry(frameRecord, file, scenePort,
        chapter ? [1028, 1027] : [53, 1068],
        chapter ? [129, 195, 845, 1268] : [219, 207, 944, 1264]);
      const paper = mature.patches.find(item => item.id === plaque.paperPatchId);
      const paperPage = mature.pages.find(item => item.id === paper.pageId);
      copy(paperPage, resolve(matureDir, paperPage.path));
      patches.push({...paper, ...mesh.paper, order: patches.length,
        uvXY: mesh.paper.uvXY.map((value, axis) => value * (axis % 2 ? paperPage.height : paperPage.width))});
      patches.push({id, ...mesh.frame, order: patches.length, pageId: frameRecord.id,
        parentPortId: plaque.supportPortId});
      plaques.push({...plaque, supportPatchId: null, framePort: scenePort,
        paperBindings: mesh.bindings, textBindings: mesh.bindings});
      continue;
    }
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
  for (const page of details) copy(page, resolve(middleDetailDir, page.path));
  const manifest = {
    schemaVersion: 1, canvas: mature.canvas, masterSha256: entry.sha256,
    ages: mature.ages, pages, patches, plaques, ports,
    ...(sourceLayers ? {sourceLayers: {pageId: 'age-base', layers: sourceLayers, offsets: sourceOffsets}} : {}),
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
if (fourPlaques || localSupports || cleanFrames) anchors.push(['chapter-b', [524, 868]], ['section-b', [602, 850]]);
buildAge('middle', entry, 940, middle.pages, anchors);
