import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import { PNG } from 'pngjs';
import { ShapeUtils, Vector2 } from 'three';
import { auditFidelityArt } from './audit-fidelity-art.mjs';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const workspace = new URL('../../../', import.meta.url);
const build = new URL('build/qa/fidelity-execution-baseline/', workspace);
const hasRegistration = process.argv[2] === '--registration';
const registration = hasRegistration ? process.argv[3] : null;
if (hasRegistration && !registration) throw Error('请指定根颈局部配准报告');
const file = new URL((hasRegistration ? 'static-art-candidate-registered' : 'static-art-candidate') + '/tree_art.json', build);
const main = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const masterFile = new URL(main.masterPath, root);
const master = PNG.sync.read(readFileSync(masterFile));
for (const script of ['probe-fidelity-visible-layers.mjs', 'probe-fidelity-plaque-mesh.mjs']) {
  execFileSync(process.execPath, [fileURLToPath(new URL(script, import.meta.url))], { stdio: 'inherit' });
}
const rings = JSON.parse(readFileSync(new URL('枝牌开孔环网格.json', build)));
const pages = [], patches = [], ports = [], plaques = [];
function addPage(id, path) {
  const bytes = readFileSync(path);
  const { width, height } = PNG.sync.read(bytes);
  const size = { width, height };
  pages.push({ id, path: relative(dirname(fileURLToPath(file)), fileURLToPath(path)).replaceAll('\\', '/'),
    ...size, sha256: createHash('sha256').update(bytes).digest('hex') });
  return size;
}

const geometry = { youngPageId: null, materialAges: null, birthAge: 0, matureAge: 1 };
const [w] = main.canvas;
mkdirSync(new URL('.', file), { recursive: true });
const layerGeometry = new Map();
const originalPages = new Map();
for (const role of ['rear', 'shared', 'middle', 'front']) {
  const region = main.visibleSource.regions.find(item => item.layer === role);
  const original = PNG.sync.read(readFileSync(new URL('visible-layers/' + region.id + '.png', build)));
  originalPages.set(region.id, original);
  let left = original.width, top = original.height, right = 0, bottom = 0;
  for (let y = 0; y < original.height; y++) {
    for (let x = 0; x < original.width; x++) {
      if (!original.data[(y * original.width + x) * 4 + 3]) continue;
      left = Math.min(left, x);
      top = Math.min(top, y);
      right = Math.max(right, x + 1);
      bottom = Math.max(bottom, y + 1);
    }
  }
  if (right <= left || bottom <= top) throw Error(region.id + ' 没有可见像素');
  const cropped = new PNG({ width: right - left, height: bottom - top });
  for (let y = 0; y < cropped.height; y++) {
    const start = ((top + y) * original.width + left) * 4;
    original.data.copy(cropped.data, y * cropped.width * 4, start, start + cropped.width * 4);
  }
  const path = new URL(region.id + '.png', file);
  writeFileSync(path, PNG.sync.write(cropped));
  addPage(region.id, path);
  const rest = [[left, top], [right, top], [right, bottom], [left, bottom]];
  layerGeometry.set(region.id, rest);
  patches.push({ id: region.id, ...geometry, order: patches.length, pageId: region.id,
    parentPortId: null, restXY: rest.flat(), uvXY: [0, 0, cropped.width, 0, cropped.width, cropped.height, 0, cropped.height],
    indices: [0, 1, 2, 0, 2, 3] });
}
for (const ring of rings) addPage(ring.id, new URL(ring.path, root));
const paperPage = addPage('parchment', new URL('raw/parchment-source-v1.png', root));

function bindAt(positions, indices, point) {
  for (let i = 0; i < indices.length; i += 3) {
    const [a, b, c] = indices.slice(i, i + 3).map(index => positions[index]);
    const cross = ([x, y], [X, Y], [u, v]) => (X - x) * (v - y) - (Y - y) * (u - x);
    const area = cross(a, b, c);
    const weights = [cross(b, c, point), cross(c, a, point), cross(a, b, point)].map(value => value / area);
    if (weights.every(weight => weight >= -1e-9 && weight <= 1 + 1e-9)) {
      return { triangle: i / 3, barycentric: weights.map(weight => Math.max(0, Math.min(1, weight))) };
    }
  }
  throw Error('找不到实体绑定三角 ' + point.join(','));
}

const shared = main.visibleSource.regions.find(region => region.layer === 'shared');
const sharedImage = originalPages.get(shared.id);
const sharedPatch = patches.find(patch => patch.id === shared.id);
const supportSheet = PNG.sync.read(readFileSync(new URL(main.plaqueSupportDraft.source, root)));
const nativeJoin = main.plaqueNativeJoinDraft;
const blend = main.plaqueSupportBlendDraft;
const sharedAnchors = new Map(main.plaqueSharedAnchorDraft.anchors.map(item => [item.id, item.motherAnchor]));
for (const placement of main.plaqueRootClearanceDraft.placements) {
  const id = placement.id;
  const frame = main.plaques.find(item => item.id === placement.source);
  const ring = rings.find(item => item.id === placement.source);
  const point = sharedAnchors.get(id) ?? placement.anchor;
  if (sharedImage.data[(point[1] * w + point[0]) * 4 + 3] < 128) {
    throw Error(id + ' 母枝挂点在共享层内无实体像素');
  }
  const support = main.plaqueSupportDraft.placements.find(item => item.id === id);
  const port = { id: id + '-mother', patchId: shared.id,
    ...bindAt(layerGeometry.get(shared.id), sharedPatch.indices, point),
    widthPx: support ? support.rootSolidColumn * placement.scale : 12 };
  ports.push(port);
  const rest = ring.vertices.map(([x, y]) => [
    placement.anchor[0] + (x - frame.sourceJoinPoint[0]) * placement.scale,
    placement.anchor[1] + (y - frame.sourceJoinPoint[1]) * placement.scale,
  ]);
  const paperPatchId = id + '-paper';
  let supportPatchId = null;
  let framePort = point;
  if (support) {
    supportPatchId = id + '-support';
    const [x, y, width, height] = support.sourceCrop;
    const texture = new PNG({ width, height });
    for (let row = 0; row < height; row++) {
      const offset = ((y + row) * supportSheet.width + x) * 4;
      supportSheet.data.copy(texture.data, row * width * 4, offset, offset + width * 4);
    }
    const [rx, ry] = support.sourceRootPort;
    if (support.sourceRootFadeOffsets) {
      const [start, end] = support.sourceRootFadeOffsets.map(value => rx + value);
      for (let column = 0; column < width; column++) {
        const t = Math.max(0, Math.min(1, (x + column + .5 - start) / (end - start)));
        const opacity = t * t * (3 - 2 * t);
        for (let row = 0; row < height; row++) {
          const alpha = (row * width + column) * 4 + 3;
          texture.data[alpha] = Math.round(texture.data[alpha] * opacity);
        }
      }
    }
    if (id === blend.id) {
      const [start, end] = blend.sourceRightRootFadeOffsets.map(value => rx + value);
      for (let row = 0; row < height; row++) for (let column = 0; column < width; column++) {
        const alpha = (row * width + column) * 4 + 3;
        texture.data[alpha] *= Math.max(0, Math.min(1, (end - (x + column + 0.5)) / (end - start)));
      }
    }
    const path = new URL(supportPatchId + '.png', file);
    writeFileSync(path, PNG.sync.write(texture));
    addPage(supportPatchId, path);

    const [fx, fy] = support.sourceFramePort;
    const [u, v] = support.frameJoin;
    const end = [placement.anchor[0] + (u - frame.sourceJoinPoint[0]) * placement.scale,
      placement.anchor[1] + (v - frame.sourceJoinPoint[1]) * placement.scale];
    framePort = end;
    const sourceVector = [fx - rx, fy - ry];
    const targetVector = end.map((value, axis) => value - point[axis]);
    const scale = Math.hypot(...targetVector) / Math.hypot(...sourceVector);
    const angle = Math.atan2(targetVector[1], targetVector[0]) - Math.atan2(sourceVector[1], sourceVector[0]);
    const map = ([px, py]) => {
      const dx = px - rx, dy = py - ry;
      return [point[0] + scale * (dx * Math.cos(angle) - dy * Math.sin(angle)),
        point[1] + scale * (dx * Math.sin(angle) + dy * Math.cos(angle))];
    };
    patches.push({ id: supportPatchId, ...geometry, order: patches.length, pageId: supportPatchId,
      parentPortId: port.id, outsidePaperPatchId: paperPatchId, supportAxis: [...point, ...end],
      restXY: [[x, y], [x + width, y], [x + width, y + height], [x, y + height]].flatMap(map),
      uvXY: [0, 0, width, 0, width, height, 0, height], indices: [0, 1, 2, 0, 2, 3] });
  }

  const hole = ring.vertices.slice(ring.holeStart);
  const paperTriangles = ShapeUtils.triangulateShape(hole.map(([x, y]) => new Vector2(x, y)), []);
  const [frameWidth, frameHeight] = ring.sourceSize;
  patches.push({
    id: paperPatchId, ...geometry, order: patches.length, pageId: 'parchment',
    parentPortId: port.id,
    restXY: rest.slice(ring.holeStart).flat(),
    uvXY: hole.flatMap(([x, y]) => [x / frameWidth * paperPage.width, y / frameHeight * paperPage.height]),
    indices: paperTriangles.flat(),
  });
  const outline = id === nativeJoin.id ? nativeJoin.frameOutline
    : id === blend.id ? blend.frameOutline : support?.frameOutline ?? placement.frameOutline;
  const frameClip = outline ? { outline, origin: rest[0], scale: placement.scale } : null;
  patches.push({ id, ...geometry, order: patches.length, pageId: ring.id, frameClip,
    parentPortId: port.id, restXY: rest.flat(), uvXY: ring.vertices.flat(), indices: ring.indices });

  // 从实际轮廓取四个方向的接点，绑定到同一环网格的顶点。
  const [l, t, r, b] = frame.textSafeRectInclusive;
  const center = [(l + r) / 2, (t + b) / 2];
  const window = ring.vertices.slice(ring.holeStart);
  const exits = [[1, -1], [0, 1], [1, 1], [0, -1]].map(([axis, sign]) => {
    const candidates = window.filter(point => sign * (point[axis] - center[axis]) > 0);
    return candidates.reduce((best, point) =>
      Math.abs(point[1 - axis] - center[1 - axis]) < Math.abs(best[1 - axis] - center[1 - axis]) ? point : best);
  });
  const bindings = exits.map(point => {
    const vertex = ring.vertices.indexOf(point);
    return bindAt(rest, ring.indices, rest[vertex]);
  });
  plaques.push({ id, side: id.startsWith('chapter') ? 'left' : 'right', framePatchId: id, paperPatchId, supportPatchId,
    paperBindings: bindings, textBindings: bindings, supportPortId: port.id, framePort });
}
for (const mode of ['--asset', '--wide-asset']) {
  execFileSync(process.execPath, [
    fileURLToPath(new URL('probe-fidelity-static-detail.mjs', import.meta.url)), mode,
    ...(registration ? ['--registration', registration] : []),
  ], { stdio: 'inherit' });
}
const { tiles: readingDetail } = JSON.parse(readFileSync(new URL('reading-detail.json', file)));
const { tiles: readingDetailWide } = JSON.parse(readFileSync(new URL('reading-detail-wide.json', file)));
for (const tile of [...readingDetail, ...readingDetailWide]) addPage(tile.id, new URL(tile.id + '.png', file));
const art = { schemaVersion: 1, canvas: main.canvas, masterSha256: main.masterSha256,
  ages: [0, .18, .42, .7, 1], pages, patches, ports, plaques, readingDetail, readingDetailWide,
  rootGlow: main.rootGlowDraft };
mkdirSync(new URL('.', file), { recursive: true });
const encoded = JSON.stringify(art) + '\n';
writeFileSync(file, encoded);
const audit = auditFidelityArt(fileURLToPath(file), { masterPath: fileURLToPath(masterFile) });
const report = { ...audit, masterSha256: main.masterSha256,
  artSha256: createHash('sha256').update(encoded).digest('hex'),
  untrimmedTreeDecodedBytes: [...originalPages.values()].reduce((sum, page) => sum + page.data.length, 0),
  treeDecodedBytes: pages.slice(0, 4).reduce((sum, page) => sum + page.width * page.height * 4, 0),
  pageDecodedBytes: pages.reduce((sum, page) => sum + page.width * page.height * 4, 0),
  pageSources: pages.map(({ id, width, height, sha256 }) => ({ id, width, height, sha256 })) };
writeFileSync(new URL('audit.json', new URL('.', file)), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(audit));
